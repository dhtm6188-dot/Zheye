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
  var transfers = [ObjectIdentifier: TransferFeedback]()
  func openBooks(_ url: URL) { prepareDelivery(url, air: false) }
  func send(_ url: URL) { prepareDelivery(url, air: true) }
  @Published var picture: CGImage?
  @Published var working = false
  @Published var force = false
  @Published var ready = false
  @Published var message = ""
  @Published var info = ""
  private var textCopy = false
  var layoutSummary: String {
    if let original = originalText?.book, doc == nil && !textCopy {
      return tr(
        "TXT · \(original.parts.count) 段 · 无需 OCR",
        "TXT · \(original.parts.count) paragraphs · No OCR needed")
    }
    return info
  }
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
    guard
      ["txt", "pdf"].contains(url.pathExtension.lowercased())
        || (shelfBook?.url == url && accepts(url))
    else {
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
              self.value = Double(i + 1) / Double(total) * 0.94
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
          self.textCopy = shelfBook != nil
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
  @State private var over = false

  private var busy: Bool { m.working || m.importing || m.sending }
  private var exportReady: Bool {
    m.ready && !busy && m.length > 0 && m.currentLook == m.look
  }
  var body: some View {
    VStack(spacing: 0) {
      toolbar
      Color.black.opacity(0.09).frame(height: 1)
      HStack(spacing: 0) {
        settings
        Color.black.opacity(0.07).frame(width: 1)
        phonePreview
      }
    }
    .frame(minWidth: 808, minHeight: 670)
    .preferredColorScheme(.light).tint(Ink.accent)
    .onChange(of: m.look) { _, _ in m.reflow() }
  }

  private var toolbar: some View {
    HStack(spacing: 14) {
      Wordmark()
      Divider().frame(height: 22).padding(.horizontal, 3)
      Button {
        m.goHome()
      } label: {
        Label(tr("返回书架", "Back to shelf"), systemImage: "chevron.left")
          .font(.system(size: 14, weight: .medium)).frame(height: 36)
      }.buttonStyle(InkLink()).disabled(busy).keyboardShortcut("[", modifiers: .command)
      Spacer(minLength: 8)
      if m.ready {
        Button {
          m.clear()
        } label: {
          Label(tr("清空", "Clear"), systemImage: "xmark.circle")
            .foregroundStyle(Ink.muted).frame(height: 36)
        }.buttonStyle(.plain).disabled(busy)
          .help(
            tr("清空当前排版，保留原文件和书架副本。", "Clear the layout only. Source and shelf copies stay intact."))
        if let book = m.result {
          Button {
            m.openBooks(book)
          } label: {
            Label(tr("用图书打开", "Open in Books"), systemImage: "book")
          }.buttonStyle(BookActionStyle(width: Language.english ? 137 : 118)).disabled(busy)
        } else {
          Button {
            m.save(air: false)
          } label: {
            Label(tr("保存到书架", "Save to shelf"), systemImage: "books.vertical")
          }.buttonStyle(BookActionStyle(width: Language.english ? 132 : 118)).disabled(!exportReady)
        }
        Button {
          m.save(air: true)
        } label: {
          Label(
            m.result == nil
              ? tr("生成 EPUB 并投送", "Build EPUB & AirDrop") : tr("再次隔空投送", "AirDrop again"),
            systemImage: "airplayaudio")
        }.buttonStyle(BookActionStyle(width: Language.english ? 184 : 164, kind: .primary))
          .disabled(!exportReady)
      } else {
        Button {
          if let url = Bundle.main.url(forResource: "Sample", withExtension: "pdf") { m.load(url) }
        } label: {
          Label(tr("试读样书", "Try sample"), systemImage: "book")
        }.buttonStyle(InkLink()).disabled(busy)
        Button(action: m.choose) {
          Label(tr("选择本地书籍", "Choose a book"), systemImage: "folder")
        }.buttonStyle(BookActionStyle(width: Language.english ? 145 : 130, kind: .primary))
          .disabled(busy).keyboardShortcut("o")
      }
    }.padding(.horizontal, 34).frame(height: 70).background(Ink.canvas)
  }

  private var settings: some View {
    GeometryReader { geo in
      let gap = max(14, min(35, (geo.size.height - (m.ready ? 508 : 477)) / 8))
      let controlGap = max(15, min(25, 15 + (geo.size.height - 635) / 17))
      ScrollView {
        VStack(alignment: .leading, spacing: gap) {
          HStack(spacing: 11) {
            Text(tr("书籍排版", "Book layout")).font(.system(size: 22, weight: .semibold))
            GiltRule()
            Spacer()
            Label(tr("仅限本机", "On device"), systemImage: "lock.fill")
              .font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.muted)
          }
          VStack(alignment: .leading, spacing: 12) {
            bookCard
            if m.ready { BooksAfterAirDrop().disabled(busy) }
          }
          recognition
          Divider()
          TextOptions(m: m) {
            if m.isTranslation { m.setChinese(m.chineseMode) } else { m.startEnglish() }
          }
          Divider()
          typography(spacing: controlGap)
        }.padding(.horizontal, 32).padding(.top, 24).padding(.bottom, 22)
      }.scrollBounceBehavior(.basedOnSize)
    }.frame(width: Language.english ? 442 : 406).background(Ink.canvas)
  }

  private var bookCard: some View {
    Group {
      if m.ready {
        HStack(spacing: 14) {
          Jacket(info: m.details ?? BookInfo(title: m.name), width: 50)
          VStack(alignment: .leading, spacing: 6) {
            Text(m.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
              .truncationMode(.middle).help(m.name)
            Text(m.layoutSummary).font(.system(size: 12)).foregroundStyle(Ink.muted)
              .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
              Button(tr("查看导入结果", "Review import")) { m.importComplete = true }
              Divider().frame(height: 12)
              Button(tr("更换书籍", "Change book"), action: m.choose).keyboardShortcut("o")
            }.buttonStyle(InkLink()).font(.system(size: 12, weight: .medium))
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 16).frame(minHeight: 100)
      } else {
        Button(action: m.choose) {
          HStack(spacing: 15) {
            Image(systemName: "plus.circle").font(.system(size: 27, weight: .light))
              .foregroundStyle(Ink.accent)
            VStack(alignment: .leading, spacing: 6) {
              Text(tr("选择或拖入一本书", "Choose or drop a book")).font(
                .system(size: 16, weight: .semibold))
              Text(tr("支持 PDF、扫描书和 UTF-8 TXT", "PDF, scanned books and UTF-8 TXT"))
                .font(.system(size: 12)).foregroundStyle(Ink.muted)
            }
          }.frame(maxWidth: .infinity, minHeight: 100).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
    .background(
      over ? Ink.rose : (m.ready ? Color(.sRGB, white: 0.98, opacity: 1) : Ink.wash),
      in: RoundedRectangle(cornerRadius: 12)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .strokeBorder(
          over ? Ink.accent : (m.ready ? .black.opacity(0.07) : Ink.accent.opacity(0.36)),
          style: StrokeStyle(lineWidth: 1, dash: m.ready && !over ? [] : [5, 4])
        )
        .allowsHitTesting(false)
    }
    .disabled(busy)
    .onDrop(of: [UTType.fileURL.identifier], isTargeted: $over, perform: m.drop)
  }

  private var recognition: some View {
    VStack(alignment: .leading, spacing: 9) {
      Toggle(tr("下次导入 PDF 时全书 OCR", "OCR every page on the next PDF import"), isOn: $m.force)
        .toggleStyle(InkCheck()).font(.system(size: 14, weight: .medium))
        .help(
          tr(
            "仅对之后导入的 PDF 生效。需重新导入才能处理当前 PDF。全书 OCR 可能误识别人名和数字。",
            "Applies to future PDF imports. Reimport this PDF to change recognition.")
        )
        .disabled(busy)
      VStack(alignment: .leading, spacing: 5) {
        ocrHint(
          false, tr("不勾选", "Off"),
          tr("优先提取文字，扫描页和疑似乱码页才用 OCR。", "Use OCR only for scans or garbled text."))
        ocrHint(
          true, tr("勾选后", "On"),
          tr("每页都用 OCR，较慢，适合复制后文字乱码的 PDF。", "Scan every page. Slower, best for garbled PDFs."))
      }
    }
  }
  private func ocrHint(_ enabled: Bool, _ label: String, _ detail: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(label).fontWeight(.medium).foregroundStyle(m.force == enabled ? Ink.accent : Ink.muted)
        .frame(width: Language.english ? 24 : 39, alignment: .leading)
      Text(detail).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
    }.font(.system(size: 12))
  }

  private func typography(spacing: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: spacing) {
      HStack {
        Text(tr("阅读样式", "Typography")).font(.system(size: 16, weight: .semibold))
        Spacer()
        Button {
          m.look = Look()
        } label: {
          Label(tr("恢复默认", "Reset"), systemImage: "arrow.counterclockwise")
            .font(.system(size: 12))
        }.buttonStyle(InkLink())
      }
      HStack(spacing: 12) {
        Text(tr("字体", "Font")).frame(width: labelWidth, alignment: .leading)
        Picker(tr("字体", "Font"), selection: $m.look.serif) {
          Text(tr("苹方", "PingFang")).tag(false)
          Text(tr("宋体", "Songti")).tag(true)
        }.labelsHidden().pickerStyle(.segmented)
      }
      adjust(tr("字号", "Size"), $m.look.size, 16...26, 1, "%.0f")
      adjust(tr("行距", "Spacing"), $m.look.pitch, 1.4...2.2, 0.1, "%.1f")
      adjust(tr("边距", "Margins"), $m.look.margin, 18...42, 2, "%.0f")
      Toggle(
        tr("按完整句子拆分中文长段", "Split long Chinese paragraphs at sentence boundaries"),
        isOn: $m.look.easy
      )
      .toggleStyle(InkCheck()).font(.system(size: 13))
      .help(tr("只调整分段，不修改文字。", "Only paragraph breaks change."))
    }.disabled(busy)
  }
  private var labelWidth: CGFloat { Language.english ? 55 : 30 }
  private func adjust(
    _ label: String, _ value: Binding<Double>, _ bounds: ClosedRange<Double>, _ step: Double,
    _ fmt: String
  ) -> some View {
    HStack(spacing: 12) {
      Text(label).frame(width: labelWidth, alignment: .leading)
      Slider(value: value, in: bounds, step: step).accessibilityLabel(label)
      Text(String(format: fmt, value.wrappedValue)).monospacedDigit().foregroundStyle(Ink.muted)
        .frame(width: 30, alignment: .trailing)
    }
  }

  private var phonePreview: some View {
    VStack(spacing: 16) {
      HStack(spacing: 16) {
        turnPage(-1)
        if let cg = m.picture {
          Image(decorative: cg, scale: 2).resizable().interpolation(.high).scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 7)
        } else {
          Text(m.working ? tr("正在准备预览", "Preparing preview") : tr("请重新调整排版", "Adjust the layout"))
            .foregroundStyle(Ink.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        turnPage(1)
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
      VStack(spacing: 5) {
        if m.working && m.stageTitle.isEmpty {
          HStack {
            Text(m.message)
            Button(tr("取消", "Cancel")) { m.cancel.cancel() }.buttonStyle(InkLink())
          }
          ProgressView(value: m.value).frame(width: 160)
        } else {
          Text(m.ready ? tr("手机预览", "Phone preview") : tr("排版示例", "Sample preview"))
            + Text("   ·   \(m.page + 1) / \(m.length)")
          Text(
            m.message.isEmpty ? tr("实际分页以阅读器为准", "Page breaks may vary in your reader") : m.message
          )
          .font(.caption).foregroundStyle(Ink.muted).lineLimit(1)
        }
      }.font(.system(size: 13, weight: .medium)).monospacedDigit().frame(height: 38)
    }.padding(.horizontal, 16).padding(.vertical, 20)
      .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity).background(Ink.stage)
  }

  private func turnPage(_ direction: Int) -> some View {
    Button {
      m.display(m.page + direction)
    } label: {
      Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
        .font(.system(size: 14, weight: .medium)).frame(width: 32, height: 32)
        .background(.white, in: Circle()).overlay(Circle().stroke(.black.opacity(0.06)))
    }.buttonStyle(.plain)
      .keyboardShortcut(direction < 0 ? .leftArrow : .rightArrow, modifiers: [])
      .accessibilityLabel(direction < 0 ? tr("上一页", "Previous page") : tr("下一页", "Next page"))
      .disabled(busy || !(0..<m.length).contains(m.page + direction))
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
