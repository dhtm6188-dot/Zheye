import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

private let sample = Manuscript(parts: [
  Para(text: "一  迟到的信", heading: true),
  Para(text: "渡船到岸的时候，雨刚好停了。石阶上坐着个穿蓝布衫的老人，正把鞋里的水一只一只倒出来。"),
  Para(text: "“请问，邮局怎么走？”"), Para(text: "“寄信，还是取信？”"), Para(text: "“取信。”"),
  Para(text: "老人抬头看了看我，把两只鞋并排摆在身边，往石阶的另一头挪了挪。"),
  Para(text: "“那你得等一等。邮局还在河对岸。”"),
  Para(text: "我顺着他指的方向望过去。对岸一排矮房子，白墙在水里晃，屋顶上的炊烟被风吹得紧贴着瓦面。我刚从那里过来，连一块绿色的招牌也没见到。"),
  Para(text: "“您是说，我坐反了船？”"), Para(text: "“船没坐反。今天星期三，邮局过河。”"),
  Para(text: "过了十来分钟，一条小木船从芦苇后面钻出来。船头坐着个姑娘，膝盖上搁着一只绿色的木箱。"),
  Para(text: "船还没靠稳，她就从箱子里抽出一封信，隔着老远朝我挥了挥。"),
])
func localFolder() throws -> URL {
  var dir = try FileManager.default.url(
    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
  ).appendingPathComponent("LocalBooks.noindex", isDirectory: true)
  try FileManager.default.createDirectory(
    at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  var attr = URLResourceValues()
  attr.isExcludedFromBackup = true
  try dir.setResourceValues(attr)
  return dir
}
final class Model: ObservableObject, @unchecked Sendable {
  @Published var look = Look()
  @Published var chineseMode = ChineseMode.preferred
  @Published var isTranslation = false
  @Published var translationJob: EnglishJob?
  @Published var includeEnglish = false
  var translatedText: Manuscript?
  var originalText: TextSource?
  @Published var saved = [URL]()
  var sharing: NSSharingService?
  @Published var catalog = [LibraryBook]()
  @Published var shelf = true
  @Published var focusID = ""
  @Published var scanning = false
  @Published var importing = false
  @Published var search = ""
  @Published var notice = ""
  var preferID: String?
  var scanID = 0
  var details: BookInfo?
  let shelfQueue = DispatchQueue(label: "local.shelf", qos: .userInitiated)
  func accepts(_ url: URL) -> Bool {
    guard url.isFileURL, url.pathExtension.lowercased() == "epub",
      let folder = try? localFolder(),
      url.deletingLastPathComponent().standardizedFileURL.path == folder.standardizedFileURL.path,
      let keys = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
      keys.isRegularFile == true, keys.isSymbolicLink == false
    else { return false }
    return true
  }
  @Published var stageTitle = ""
  @Published var activityName = ""
  @Published var importComplete = false
  @Published var fromCloud = false
  @Published var complexFile = false
  @Published var toast = ""
  @Published var trashUndo: ShelfTrash?
  @Published var sending = false
  var pendingDrop: UUID?
  var toastID = UUID()
  var shareDelegate: TransferFeedback?
  func openBooks(_ url: URL) { prepareDelivery(url, air: false) }
  func send(_ url: URL) { prepareDelivery(url, air: true) }
  @Published var picture: CGImage?
  @Published var working = false
  @Published var force = false
  @Published var ready = false
  @Published var message = ""
  @Published var info = ""
  @Published var name = ""
  @Published var value = 0.0
  @Published var page = 0
  @Published var length = 0
  @Published var result: URL?
  var doc: PDFDocument?, source: URL?
  var manuscript = sample, leaves = [Leaf]()
  var task: Task<Void, Never>?
  var generation = 0
  var currentLook = Look()
  let queue = DispatchQueue(label: "local.layout", qos: .userInitiated)
  var cancel = Progress(totalUnitCount: 1)
  init() {
    shelfQueue.async { clearOldCopies() }
    refresh()
    reflow(now: true)
  }
  func reflow(now: Bool = false, afterLoad: Bool = false) {
    result = nil
    task?.cancel()
    generation += 1
    let token = generation
    let book = manuscript
    let style = look
    task = Task { @MainActor in
      if !now { try? await Task.sleep(nanoseconds: 200_000_000) }
      if Task.isCancelled { return }
      self.working = true
      self.message = tr("正在重新分页", "Updating preview")
      self.value = afterLoad ? 0.98 : 0.5
      let work = Progress(totalUnitCount: 1)
      self.cancel = work
      self.queue.async {
        do {
          let pages = try paginate(book, style, stop: { work.isCancelled })
          DispatchQueue.main.async {
            guard token == self.generation else { return }
            let old = self.length
            self.currentLook = style
            self.leaves = pages
            self.length = pages.count
            self.display(old == 0 ? 0 : Int(Double(self.page) * Double(pages.count) / Double(old)))
            self.working = false
            self.message = ""
            self.stageTitle = ""
            if afterLoad { self.importComplete = true }
          }
        } catch {
          DispatchQueue.main.async {
            if token == self.generation {
              self.working = false
              self.stageTitle = ""
              self.message = tr("请重新调整排版。", "Adjust the layout and retry.")
              self.leaves = []
              self.length = 0
              self.picture = nil
              if afterLoad {
                self.notice = tr("未能完成排版，请检查原件。", "Layout failed. Check the source file.")
              }
            }
          }
        }
      }
    }
  }
  func display(_ i: Int) {
    guard leaves.indices.contains(i) else { return }
    page = i
    picture = preview(leaves, i, look, doc)
  }
  func clear() {
    doc = nil
    source?.stopAccessingSecurityScopedResource()
    source = nil
    details = nil
    manuscript = sample
    originalText = nil
    translatedText = nil
    includeEnglish = false
    isTranslation = false
    name = ""
    ready = false
    message = ""
    info = ""
    result = nil
    page = 0
    reflow(now: true)
  }
  func choose() {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.pdf, .plainText]
    p.allowsMultipleSelection = false
    p.canChooseDirectories = false
    p.message = tr(
      "支持本地文件和已下载到这台 Mac 的 iCloud 文件。", "Select a local file or a downloaded iCloud file.")
    p.prompt = tr("开始解析", "Import")
    if p.runModal() == .OK, let url = p.url { load(url) }
  }
  func load(_ url: URL, shelfBook: LibraryBook? = nil) {
    guard !working && !importing && !sending else {
      busyAlert()
      return
    }
    guard url.isFileURL else {
      notice = tr("请选择本机文件。", "Choose a file on this Mac.")
      return
    }
    guard ["txt", "pdf"].contains(url.pathExtension.lowercased()) || (shelfBook?.url == url && accepts(url)) else {
      notice = tr("请选择 PDF 或 TXT。", "Choose a PDF or TXT file.")
      return
    }
    let scope = url.startAccessingSecurityScopedResource()
    do { fromCloud = try isDownloaded(url) } catch {
      if scope { url.stopAccessingSecurityScopedResource() }
      failImport(error.localizedDescription)
      return
    }
    shelf = false
    toast = ""
    importComplete = false
    activityName = url.lastPathComponent
    stageTitle =
      fromCloud ? tr("读取已下载的本机副本", "Reading local copy") : tr("正在解析书籍", "Processing book")
    task?.cancel()
    generation += 1
    working = true
    value = 0
    message = tr("正在打开书籍", "Opening book")
    result = nil
    let mode = chineseMode
    let scanAll = force
    let work = Progress(totalUnitCount: 1)
    cancel = work
    queue.async {
      do {
        let pdf: PDFDocument?
        let book: Manuscript
        if shelfBook != nil {
          pdf = nil
          book = try epubText(url) { i, total in
            if work.isCancelled { throw CancellationError() }
            DispatchQueue.main.async {
              self.value = Double(i+1) / Double(total) * 0.94
              self.message = tr("提取文字副本", "Extracting text") + "  ·  \(i+1) / \(total)"
            }
          }
        } else if url.pathExtension.lowercased() == "txt" {
          pdf = nil
          book = try readTXT(url)
        } else {
          guard let original = PDFDocument(url: url) else { throw Failure("无法打开，请检查文件是否完整。") }
          pdf = original
          book = try parse(original, force: scanAll) { n, total, scan in
            if work.isCancelled { throw CancellationError() }
            if scan || n % max(total / 120, 1) == 0 {
              DispatchQueue.main.async {
                self.value = 0.94 * Double(n + 1) / Double(total)
                self.message =
                  (scan ? tr("本机识别", "Local OCR") : tr("提取文字", "Extracting text"))
                  + "  ·  \(n+1) / \(total)"
              }
            }
          }
        }
        if work.isCancelled { throw CancellationError() }
        let raw = TextSource(book: book, info: shelfBook?.info ?? infoFromOriginal(url, pdf, book))
        let converted = try raw.converted(mode, cancel: work)
        if work.isCancelled { throw CancellationError() }
        let details = converted.info
        let math = book.parts.prefix(180).contains {
          $0.text.contains("�")
            || $0.text.range(of: "[∑∏∫∆≤≥α-ω]", options: .regularExpression) != nil
        }
        DispatchQueue.main.async {
          self.complexFile = math
          self.details = details
          self.doc = pdf
          self.source?.stopAccessingSecurityScopedResource()
          self.source = scope ? url : nil
          self.name = details.title
          self.originalText = raw
          self.translatedText = nil
          self.includeEnglish = false
          self.isTranslation = false
          self.manuscript = converted.book
          self.page = 0
          self.length = 0
          self.ready = true
          self.info =
            pdf == nil
            ? (shelfBook == nil
                ? tr("本地 TXT  ·  \(book.parts.count) 段", "TXT · \(book.parts.count) paragraphs")
                : tr("EPUB 纯文字副本 · 不含图片和原版式", "EPUB text copy · No images or original layout"))
            : tr(
              "原书 \(book.total) 页   ·   OCR \(book.scans) 页   ·   保留原图 \(book.images) 页",
              "\(book.total) pages · \(book.scans) OCR · \(book.images) image pages")
          self.reflow(now: true, afterLoad: true)
        }
      } catch {
        if scope { url.stopAccessingSecurityScopedResource() }
        DispatchQueue.main.async {
          self.stageTitle = ""
          self.working = false
          if error is CancellationError {
            self.message = tr("已取消", "Canceled")
            self.report(tr("已取消本次操作", "Task canceled"))
          } else {
            self.failImport(error.localizedDescription)
          }
        }
      }
    }
  }
  func save(air: Bool) {
    if let url = result, accepts(url) {
      if air { send(url) } else { goHome() }
      return
    }
    guard ready, !working, !leaves.isEmpty, look == currentLook else {
      notice = tr("当前排版尚未就绪，请稍后重试。", "Layout is still in progress.")
      return
    }
    let style = look
    let src = doc
    let work = Progress(totalUnitCount: 1)
    let book = manuscript
    let record = details
    stageTitle = tr("正在保存到书架", "Adding to shelf")
    activityName = name
    working = true
    value = 0
    message = tr("生成 EPUB", "Building EPUB")
    cancel = work
    queue.async {
      do {
        let dir = try localFolder()
        let label = "舒读版-" + UUID().uuidString.prefix(8)
        let tmp = dir.appendingPathComponent("." + label + ".part")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let out = dir.appendingPathComponent(label + ".epub")
        try makeEPUB(book, title: label, look: style, to: tmp, source: src) { i in
          if work.isCancelled { throw CancellationError() }
          if i == book.parts.count {
            DispatchQueue.main.async {
              self.message = tr("正在嵌入原图页", "Embedding page images")
              self.value = 0.96
            }
          } else if i % max(1, book.parts.count / 90) == 0 {
            DispatchQueue.main.async { self.value = 0.9 * Double(i) / Double(book.parts.count) }
          }
        }
        if work.isCancelled { throw CancellationError() }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmp.path)
        try FileManager.default.moveItem(at: tmp, to: out)
        var issue = false
        if var info = record {
          info.edition = String(label.prefix(while: { $0 != "-" }))
          do { try remember(info, for: out) } catch { issue = true }
        }
        let warn = issue
        DispatchQueue.main.async {
          self.preferID = out.lastPathComponent
          if warn {
            self.notice = tr(
              "书籍已保存，本机书目信息未保存。请在书架中编辑。",
              "Book saved, but metadata was not saved. Edit it on the shelf.")
          }
          self.stageTitle = ""
          self.working = false
          self.message = tr(
            "舒读版 EPUB 已保存", "Paper EPUB saved.")
          self.result = out
          self.goHome()
          if air {
            self.prepareDelivery(out, air: true)
          } else {
            self.report(tr("《", "“") + self.name + tr("》已保存到书架", "” added to shelf"))
          }
        }
      } catch {
        DispatchQueue.main.async {
          self.stageTitle = ""
          self.working = false
          if error is CancellationError {
            self.message = tr("已取消", "Canceled")
            self.report(tr("已取消本次操作", "Task canceled"))
          } else {
            self.failImport(error.localizedDescription)
          }
        }
      }
    }
  }
}
struct Studio: View {
  @ObservedObject var m: Model
  @State var over = false
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 10) {
          Wordmark()
          Spacer()
          Label(tr("仅限本机", "On device"), systemImage: "lock.fill").font(
            .system(size: 11, weight: .medium)
          ).foregroundStyle(Ink.accent).padding(.horizontal, 10).padding(.vertical, 6).background(
            Ink.rose, in: Capsule())
        }
        Button(action: m.choose) {
          VStack(spacing: 7) {
            Image(systemName: m.ready ? "doc.text" : "plus.circle").font(
              .system(size: 24, weight: .light)
            ).foregroundStyle(Ink.accent)
            Text(m.ready ? m.name : tr("选择或拖入一本书", "Choose or drop a book")).lineLimit(1)
              .truncationMode(.middle).font(.system(size: 16, weight: .medium))
            Text(m.ready ? m.info : tr("支持 PDF、扫描书和 UTF-8 TXT", "PDF, scanned books and UTF-8 TXT"))
              .font(.system(size: 12)).foregroundStyle(Ink.muted)
          }.frame(maxWidth: .infinity, minHeight: 96).background(
            over ? Ink.rose : Color.white, in: RoundedRectangle(cornerRadius: 13)
          ).overlay(
            RoundedRectangle(cornerRadius: 13).stroke(
              Ink.accent.opacity(over ? 0.8 : 0.4), style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }.buttonStyle(.plain).disabled(m.working).onDrop(
          of: [UTType.fileURL.identifier], isTargeted: $over, perform: m.drop)
        HStack {
          Toggle(tr("下次导入 PDF 时全书 OCR", "OCR every PDF page"), isOn: $m.force).toggleStyle(
            InkCheck()
          ).help(
            tr(
              "默认只识别缺字、文字过少或疑似乱码的页面。全书 OCR 较慢，容易误认数字、人名。TXT 不受影响。",
              "By default, only sparse or garbled pages use OCR. Full OCR is slower and may misread numbers or names. It does not affect TXT."
            )
          ).disabled(m.working)
          Spacer()
          if m.ready {
            Button(tr("查看导入结果", "Review")) { m.importComplete = true }.buttonStyle(InkLink())
              .disabled(m.working)
          } else {
            Button(tr("试读样书", "Try sample")) {
              if let url = Bundle.main.url(forResource: "Sample", withExtension: "pdf") {
                m.load(url)
              }
            }.buttonStyle(InkLink()).disabled(m.working)
          }
        }
        Text(
          m.force
            ? tr("每页都重新认字，较慢，适合乱码 PDF。", "Slower. Use for PDFs with a broken text layer.")
            : tr("自动提取文字，扫描页按需识别。TXT 无需 OCR。", "OCR runs as needed for PDFs. TXT skips OCR.")
        ).font(.caption).foregroundStyle(Ink.muted)
        Divider()
        TextOptions(m: m) {
          if m.isTranslation { m.setChinese(m.chineseMode) } else { m.startEnglish() }
        }
        Divider()
        HStack {
          Text(tr("阅读排版", "Layout")).font(.system(size: 16, weight: .semibold))
          Spacer()
          Toggle(tr("长段拆分", "Split long paragraphs"), isOn: $m.look.easy).toggleStyle(InkCheck())
            .disabled(m.working).help(
              tr(
                "导出时按完整句子拆分过长的中文段落，不修改文字。", "Split long Chinese paragraphs at sentence boundaries.")
            )
          Spacer()
          Button(tr("恢复默认", "Reset")) { m.look = Look() }.buttonStyle(InkLink()).disabled(m.working)
        }
        VStack(spacing: 15) {
          HStack {
            Picker("", selection: $m.look.serif) {
              Text(tr("苹方", "PingFang")).tag(false)
              Text(tr("宋体", "Songti")).tag(true)
            }.labelsHidden().pickerStyle(.segmented)
          }
          adjust(tr("字号", "Size"), $m.look.size, 16...26, 1, "%.0f")
          adjust(tr("行距", "Spacing"), $m.look.pitch, 1.4...2.2, 0.1, "%.1f")
          adjust(tr("边距", "Margins"), $m.look.margin, 18...42, 2, "%.0f")
        }.disabled(m.working)
        Spacer(minLength: 0)
        VStack(spacing: 10) {
          if m.working {
            HStack {
              Text(m.message)
              Spacer()
              Button(tr("取消", "Cancel")) { m.cancel.cancel() }.buttonStyle(InkLink())
            }
            ProgressView(value: m.value)
          } else {
            Text(m.message.isEmpty ? tr("手机预览仅供参考，实际分页以阅读器为准。", "Page breaks may vary in your reader.") : m.message).foregroundStyle(Ink.muted).font(
              .system(size: 12)
            ).lineLimit(2)
          }
          Button(action: { if m.ready { m.save(air: true) } else { m.choose() } }) {
            Label(
              m.ready
                ? (m.result == nil
                  ? tr("生成 EPUB 并投送", "Build EPUB & AirDrop") : tr("再次隔空投送", "AirDrop again"))
                : tr("选择本地书籍", "Choose a book"), systemImage: m.ready ? "airplayaudio" : "folder"
            )
            .font(.system(size: 15, weight: .medium)).foregroundStyle(.white).frame(
              maxWidth: .infinity, minHeight: 44
            ).background(Ink.accent, in: RoundedRectangle(cornerRadius: 10))
          }.buttonStyle(.plain).disabled(
            m.working || (m.ready && (m.length == 0 || m.currentLook != m.look))
          ).opacity(m.working ? 0.45 : 1)
          HStack {
            Button {
              m.goHome()
            } label: {
              Label(tr("返回书架", "Shelf"), systemImage: "chevron.left")
            }
            Spacer()
            if m.ready { Button(tr("清空", "Clear")) { m.clear() } }
            if let book = m.result {
              Button(tr("用图书打开", "Open in Books")) { m.openBooks(book) }
            } else if m.ready {
              Button(tr("保存到书架", "Save to shelf")) { m.save(air: false) }.disabled(
                m.length == 0 || m.currentLook != m.look)
            }
          }.buttonStyle(InkLink()).disabled(m.working)
        }
      }.padding(.horizontal, 32).padding(.vertical, 28).frame(width: Language.english ? 433 : 386)
        .background(.white)
      VStack(spacing: 16) {
        if let cg = m.picture {
          Image(decorative: cg, scale: 2).resizable().scaledToFit().clipShape(
            RoundedRectangle(cornerRadius: 19)
          ).shadow(color: .black.opacity(0.12), radius: 14, y: 7)
        } else {
          Spacer()
          Text(
            m.working
              ? tr("正在准备预览", "Preparing preview")
              : tr("请调整排版或选择文件", "Adjust layout or select a file")
          ).foregroundStyle(Ink.muted)
          Spacer()
        }
        HStack(spacing: 18) {
          Button {
            m.display(m.page - 1)
          } label: {
            Image(systemName: "chevron.left")
          }.disabled(m.page == 0).keyboardShortcut(.leftArrow, modifiers: [])
          Text(
            m.ready
              ? tr("手机预览  ·  \(m.page+1) / \(m.length)", "Preview  ·  \(m.page+1) / \(m.length)")
              : tr("排版示例  ·  山里的邮局", "Sample · The Hillside Post Office")
          ).font(.system(size: 12)).monospacedDigit()
          Button {
            m.display(m.page + 1)
          } label: {
            Image(systemName: "chevron.right")
          }.disabled(m.page + 1 >= m.length).keyboardShortcut(.rightArrow, modifiers: [])
        }.disabled(m.working)
      }.padding(.vertical, 24).frame(minWidth: 368, maxWidth: .infinity, maxHeight: .infinity)
        .background(Ink.stage)
    }.frame(minWidth: 754, minHeight: 670).preferredColorScheme(.light).tint(Ink.accent)
      .onChange(of: m.look) { _, _ in m.reflow() }
  }
  func adjust(
    _ label: String, _ value: Binding<Double>, _ bounds: ClosedRange<Double>, _ step: Double,
    _ fmt: String
  ) -> some View {
    HStack(spacing: 14) {
      Text(label)
      Slider(value: value, in: bounds, step: step)
      Text(String(format: fmt, value.wrappedValue)).monospacedDigit().foregroundStyle(Ink.muted)
        .frame(width: 32, alignment: .trailing)
    }
  }
}
final class Lifecycle: NSObject, NSApplicationDelegate {
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationDidFinishLaunching(_ n: Notification) {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.forEach { $0.isRestorable = false }
  }
}
#if !TESTING
  @main struct Fold: App {
    @NSApplicationDelegateAdaptor(Lifecycle.self) var life
    var body: some Scene {
      Window("折页 · Zheye", id: "main") { LibraryRoot() }.defaultSize(width: 918, height: 724)
        .windowResizability(.contentMinSize)
    }
  }

#endif
