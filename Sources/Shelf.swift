import AppKit
import SwiftUI
import UniformTypeIdentifiers

private struct EditionGroup: Identifiable {
  let id: String
  let items: [LibraryBook]
  let main: LibraryBook
}
private struct CardEditor: View {
  let book: LibraryBook
  @ObservedObject var m: Model
  @State var info: BookInfo
  @State var error = ""
  @Environment(\.dismiss) var dismiss
  init(_ book: LibraryBook, _ m: Model) {
    self.book = book
    self.m = m
    _info = State(initialValue: book.info)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text(tr("编辑书籍信息", "Edit book")).font(.title2.bold())
      HStack(alignment: .top, spacing: 24) {
        VStack(spacing: 12) {
          Jacket(info: info, width: 130)
          Button(tr("选择本机封面", "Choose cover")) {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.jpeg, .png, .heic, .tiff, .webP]
            if panel.runModal() == .OK, let url = panel.url {
              let access = url.startAccessingSecurityScopedResource()
              defer { if access { url.stopAccessingSecurityScopedResource() } }
              if let v = try? url.resourceValues(forKeys: [.fileSizeKey, .isUbiquitousItemKey]),
                (v.fileSize ?? 0) < 40_000_000, v.isUbiquitousItem != true,
                let data = try? Data(contentsOf: url), let jpg = smallJPG(data)
              {
                error = ""
                info.cover = jpg
              } else {
                error = tr("请选择小于 40 MB 的本地图片。", "Choose a local image smaller than 40 MB.")
              }
            }
          }
          if info.cover != nil {
            Button(tr("使用文字封面", "Use generated cover")) { info.cover = nil }.buttonStyle(InkLink())
          }
        }
        VStack(alignment: .leading, spacing: 8) {
          field(tr("书名", "Title"), $info.title, tr("必填", "Required"))
          field(tr("作者", "Author"), $info.author, tr("可选", "Optional"))
          field(tr("副标题", "Subtitle"), $info.subtitle, tr("可选", "Optional"))
          if book.generated {
            Text(tr("舒读版 · 明暗跟随阅读器", "Paper · Follows reader appearance")).font(.caption)
              .foregroundStyle(Ink.muted)
          } else {
            field(tr("版本", "Edition"), $info.edition, tr("例如，修订版", "e.g. Revised"))
          }
        }.frame(width: 287)
      }
      Text(
        error.isEmpty
          ? tr(
            "书名、作者和封面会随下次投送发送。原文件保持不变。",
            "AirDrop includes this title, author and cover. The original stays intact.") : error
      )
      .font(.caption).foregroundStyle(error.isEmpty ? Ink.muted : Ink.lettering)
      HStack {
        Button(tr("取消", "Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button(tr("保存", "Save")) {
          do {
            try m.updateCard(book, info: info)
            m.search = ""
            dismiss()
          } catch { self.error = error.localizedDescription }
        }
        .buttonStyle(InkPrimary()).keyboardShortcut(.defaultAction).disabled(
          info.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }.padding(28).background(.white).tint(Ink.accent)
  }
  func field(_ label: String, _ text: Binding<String>, _ hint: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).font(.caption).foregroundStyle(Ink.muted)
      TextField(hint, text: text).textFieldStyle(.roundedBorder).controlSize(.large)
    }
  }
}
private struct Volume: View {
  let item: EditionGroup
  let chosen: Bool
  let size: CGFloat
  let select: () -> Void
  let send: () -> Void
  let edit: () -> Void
  let read: () -> Void
  let reformat: () -> Void
  @State var hover = false
  var cover: some View {
    let b = item.main
    return ZStack(alignment: .topTrailing) {
      if item.items.count > 1 {
        RoundedRectangle(cornerRadius: 5).fill(Color.gray.opacity(0.18)).frame(
          width: size - 4, height: size * 1.44 - 10
        ).offset(x: 7, y: 5)
        RoundedRectangle(cornerRadius: 5).fill(.white).frame(
          width: size - 2, height: size * 1.44 - 5
        ).offset(x: 4, y: 2)
      }
      Jacket(info: b.info, width: size)
        .overlay(
          RoundedRectangle(cornerRadius: 8).inset(by: -4).stroke(
            chosen ? Ink.accent : Color.clear, lineWidth: 2)
        )
        .overlay(alignment: .topTrailing) {
          if chosen {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(
              .white
            ).frame(width: 23, height: 23).background(Ink.accent, in: Circle()).overlay(
              Circle().stroke(.white, lineWidth: 1.6)
            ).offset(x: 7, y: -7)
          }
        }
      if hover {
        Button(action: send) {
          Image(systemName: "airplayaudio").font(.system(size: 16, weight: .semibold)).frame(
            width: 34, height: 34
          ).background(.regularMaterial, in: Circle()).foregroundStyle(Ink.accent)
        }
        .buttonStyle(.plain).padding(9).frame(
          width: size, height: size * 1.44, alignment: .bottomTrailing
        ).help(tr("隔空投送 · ", "AirDrop · ") + b.caption)
      }
    }.frame(width: size, height: size * 1.44)
  }
  var face: some View {
    let b = item.main
    return VStack(alignment: .leading, spacing: 0) {
      cover
      Text(b.info.title).font(.system(size: 15, weight: .medium)).lineLimit(2).lineSpacing(3)
        .padding(.top, 15).foregroundStyle(chosen ? Ink.lettering : Color.primary)
        .multilineTextAlignment(.leading)
      if !b.info.author.isEmpty {
        Text(b.info.author).font(.system(size: 12)).foregroundStyle(Ink.muted).lineLimit(2).padding(
          .top, 5)
      }
      HStack(spacing: 6) {
        if item.items.count > 1 {
          Image(systemName: "square.stack").font(.system(size: 11))
          Text(tr("\(item.items.count) 个版本", "\(item.items.count) editions"))
          Text("·")
        }
        Text(b.caption).lineLimit(1)
      }.font(.system(size: 11)).foregroundStyle(Ink.muted).padding(.top, 7)
    }.frame(width: size, alignment: .topLeading)
  }
  var body: some View {
    let b = item.main
    let hint: String = b.info.title + " · " + b.caption + "\n" + b.info.author
    return face.contentShape(Rectangle()).onTapGesture { select() }
      .onHover { hover = $0 }.help(hint)
      .contextMenu {
        Button(tr("隔空投送 · ", "AirDrop · ") + b.caption, action: send)
        Button(tr("用 Apple 图书打开", "Open in Apple Books"), action: read)
        Divider()
        Button(tr("繁简转换或英译中 · 纯文字副本", "Convert or translate a text-only copy"), action: reformat)
        Button(tr("编辑书名与封面", "Edit book"), action: edit)
        Button(tr("在访达中显示", "Show in Finder")) {
          NSWorkspace.shared.activateFileViewerSelecting([b.url])
        }
      }
      .accessibilityLabel(Text(hint))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { select() }
      .accessibilityAction(named: Text(tr("隔空投送", "AirDrop"))) { send() }
  }
}
private struct Shelf: View {
  @ObservedObject var m: Model
  @AppStorage("compactEditions") private var group = true
  @AppStorage("titlesFirst") private var alpha = false
  @State private var editor: LibraryBook?
  @State private var over = false
  @FocusState private var searching: Bool
  @AppStorage(Language.key) private var english = false
  private var items: [EditionGroup] {
    let term = m.search.trimmingCharacters(in: .whitespacesAndNewlines)
    var buckets = [String: [LibraryBook]]()
    var order = [String]()
    for v in m.catalog {
      let k = group && v.info.title != "未命名书籍" ? v.key : v.id
      if buckets[k] == nil { order.append(k) }
      buckets[k, default: []].append(v)
    }
    let sorted = order.compactMap { k -> EditionGroup? in
      let sources = buckets[k]!
      let list = sources
      let matched = list.filter { b in
        term.isEmpty
          || [b.info.title, b.info.subtitle, b.info.author, b.caption, b.id].contains {
            $0.localizedCaseInsensitiveContains(term)
          }
      }
      guard let first = matched.first else { return nil }
      let active =
        matched.first { $0.id == m.focusID } ?? matched.first { $0.id == sources.first?.id }
        ?? first
      return EditionGroup(id: k, items: list, main: active)
    }
    return alpha
      ? sorted.sorted {
        $0.main.info.title.localizedStandardCompare($1.main.info.title) == .orderedAscending
      } : sorted
  }
  private var bar: some View {
    HStack(spacing: 15) {
      Wordmark()
      Spacer()
      Button {
        english.toggle()
      } label: {
        Label(english ? "中文" : "English", systemImage: "globe").foregroundStyle(Ink.muted)
      }.buttonStyle(.plain).disabled(m.working || m.importing)
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass").foregroundStyle(Ink.muted)
        TextField(tr("搜索书名、作者或版本", "Title, author or edition"), text: $m.search).textFieldStyle(
          .plain
        ).focused($searching)
        if !m.search.isEmpty {
          Button {
            m.search = ""
          } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.muted)
          }.buttonStyle(.plain)
        }
      }.padding(.horizontal, 12).frame(width: 233, height: 34).background(
        .black.opacity(0.043), in: RoundedRectangle(cornerRadius: 9))
      Button {
        m.shelf = false
      } label: {
        Label(tr("书籍排版", "Layout"), systemImage: "slider.horizontal.3").foregroundStyle(Ink.accent)
      }.buttonStyle(.plain).disabled(m.importing)
      Button(action: m.pickBook) {
        Label(tr("导入书籍", "Import"), systemImage: "plus").font(.system(size: 13, weight: .medium))
          .frame(width: 108, height: 35).background(
            Ink.accent, in: RoundedRectangle(cornerRadius: 9)
          ).foregroundStyle(.white)
      }.buttonStyle(.plain).keyboardShortcut("o").disabled(m.working || m.importing)
    }.padding(.horizontal, 34).frame(height: 70).background(.white)
  }
  func heading(_ list: [EditionGroup]) -> some View {
    HStack(alignment: .center, spacing: 12) {
      Text(m.search.isEmpty ? tr("我的书架", "My Books") : tr("搜索结果", "Search results")).font(
        .system(size: 25, weight: .semibold))
      Text(tr("\(list.count) 本", list.count == 1 ? "1 book" : "\(list.count) books")).font(
        .system(size: 14)
      ).foregroundStyle(Ink.muted).padding(.top, 5)
      GiltRule().padding(.top, 3)
      if m.scanning || m.importing { ProgressView().controlSize(.small) }
      Spacer()
      Toggle(tr("合并同书版本", "Group editions"), isOn: $group).toggleStyle(InkCheck()).font(
        .system(size: 12)
      ).foregroundStyle(Ink.muted)
      Picker(tr("排序", "Sort"), selection: $alpha) {
        Text(tr("最近加入", "Recent")).tag(false)
        Text(tr("书名排序", "Title")).tag(true)
      }.labelsHidden().frame(width: 108)
      Button {
        m.refresh()
      } label: {
        Image(systemName: "arrow.clockwise").frame(width: 26, height: 24)
      }.buttonStyle(.plain).help(tr("刷新书架", "Refresh shelf")).keyboardShortcut("r")
    }.padding(.horizontal, 39).padding(.top, 26).padding(.bottom, 10)
  }
  func select(_ b: LibraryBook) {
    m.focusID = b.id
    searching = false
  }
  func label(_ book: LibraryBook, _ list: [LibraryBook]) -> String {
    if list.filter({ $0.caption == book.caption }).count == 1 { return book.caption }
    let n = (list.firstIndex(where: { $0.id == book.id }) ?? 0) + 1
    return book.caption + " · " + book.modified.formatted(date: .numeric, time: .shortened) + "  #"
      + String(n)
  }
  func actions(_ item: EditionGroup) -> some View {
    let b = item.main
    return HStack(spacing: 16) {
      Jacket(info: b.info, width: 36)
      VStack(alignment: .leading, spacing: 5) {
        Text(b.info.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
        Text((b.info.author.isEmpty ? "EPUB" : b.info.author) + "   ·   " + b.caption).font(
          .caption
        ).lineLimit(1).foregroundStyle(Ink.muted)
      }.help(b.info.title + " · " + b.info.author)
      Spacer(minLength: 1)
      if item.items.count > 1 {
        Picker(
          tr("阅读版本", "Edition"),
          selection: Binding(
            get: { b.id },
            set: {
              m.focusID = $0
              m.search = ""
            })
        ) {
          ForEach(item.items) { version in Text(label(version, item.items)).tag(version.id) }
        }.labelsHidden().frame(width: 120).help(
          tr(
            "选择要投送的书籍文件。", "Choose an edition to send."
          ))
      }
      Button {
        editor = b
      } label: {
        Image(systemName: "square.and.pencil").font(.system(size: 16)).frame(width: 24, height: 32)
      }.buttonStyle(.plain).help(tr("编辑所选版本的书名、作者和封面", "Edit title, author and cover"))
      Button {
        m.direct(b, air: false)
      } label: {
        Label(tr("用图书打开", "Open in Books"), systemImage: "book").frame(width: 117, height: 39)
          .overlay(RoundedRectangle(cornerRadius: 9).stroke(.black.opacity(0.15)))
      }.buttonStyle(.plain)
      Button {
        m.direct(b, air: true)
      } label: {
        Label(tr("隔空投送", "AirDrop"), systemImage: "airplayaudio").font(
          .system(size: 14, weight: .medium)
        ).foregroundStyle(.white).frame(width: 128, height: 40).background(
          Ink.accent, in: RoundedRectangle(cornerRadius: 9))
      }.buttonStyle(.plain).keyboardShortcut("d", modifiers: [.command, .shift]).help(
        tr("投送「", "AirDrop “") + b.info.title + tr("」", "” ") + b.caption)
    }.padding(.horizontal, 35).frame(height: 86).background(.white)
  }
  @ViewBuilder func grid(_ list: [EditionGroup], _ selected: EditionGroup?) -> some View {
    if list.isEmpty {
      VStack(spacing: 15) {
        if m.scanning || m.importing {
          ProgressView()
        } else {
          Image(systemName: m.search.isEmpty ? "books.vertical" : "magnifyingglass").font(
            .system(size: 42, weight: .light)
          ).foregroundStyle(Ink.accent)
          Text(
            m.search.isEmpty
              ? tr("把第一本书放上书架", "Add your first book") : tr("没有找到相关书籍", "No books found")
          ).font(.title3.bold())
          Text(
            m.search.isEmpty
              ? tr(
                "拖入 EPUB、PDF 或 TXT，文件保存在这台 Mac 上。", "Drop an EPUB, PDF or TXT to keep on this Mac.")
              : tr("试试书名、作者或版本。", "Try a title, author or edition.")
          ).foregroundStyle(Ink.muted)
          Button(m.search.isEmpty ? tr("导入书籍", "Import") : tr("清除搜索", "Clear search")) {
            if m.search.isEmpty { m.pickBook() } else { m.search = "" }
          }
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      GeometryReader { g in
        let usable = max(600, g.size.width - 84)
        let count = max(3, Int((usable + 35) / (list.count <= 2 ? 257 : 187)))
        let gap: CGFloat = list.count <= 2 ? 54 : 34
        let size = min(
          (usable - gap * CGFloat(count - 1)) / CGFloat(count), list.count <= 2 ? 211.0 : 174.0)
        let cols = Array(
          repeating: GridItem(.fixed(size), spacing: gap, alignment: .top), count: count)
        ScrollView {
          LazyVGrid(columns: cols, alignment: .leading, spacing: 36) {
            ForEach(list) { item in
              let b = item.main
              Volume(
                item: item, chosen: item.id == selected?.id, size: size, select: { select(b) },
                send: { m.direct(b, air: true) },
                edit: {
                  select(b)
                  editor = b
                }, read: { m.direct(b, air: false) }, reformat: { m.load(b.url, shelfBook: b) })
            }
            Button(action: m.pickBook) {
              VStack(spacing: 12) {
                Image(systemName: "plus").font(.system(size: 19, weight: .medium)).frame(
                  width: 42, height: 42
                ).background(Ink.rose, in: Circle())
                Text(tr("导入书籍", "Import")).font(.system(size: 14, weight: .medium))
                Text("EPUB · PDF · TXT").font(.caption).foregroundStyle(Ink.muted)
              }.frame(width: size, height: size * 1.44).foregroundStyle(Ink.lettering).background(
                Ink.wash, in: RoundedRectangle(cornerRadius: 8)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8).stroke(
                  Ink.accent.opacity(0.30), style: StrokeStyle(lineWidth: 1, dash: [5, 5])))
            }.buttonStyle(.plain).disabled(m.importing || m.working)
          }.padding(.horizontal, 42).padding(.top, 21).padding(.bottom, 34)
        }
      }
    }
  }
  var body: some View {
    let list = items
    let selected = list.first { $0.main.id == m.focusID } ?? list.first
    return VStack(spacing: 0) {
      bar
      Divider()
      heading(list)
      grid(list, selected)
      HStack {
        Label(
          tr("本机书架 · 投送包含书名与封面", "Local shelf · AirDrop includes title and cover"),
          systemImage: "lock.fill"
        ).font(.caption).foregroundStyle(Ink.muted)
        Spacer()
        Button {
          if let folder = try? localFolder() { NSWorkspace.shared.open(folder) }
        } label: {
          Label(tr("在访达中查看", "Show in Finder"), systemImage: "folder")
        }.buttonStyle(.plain).foregroundStyle(Ink.muted).font(.caption)
      }.padding(.horizontal, 39).padding(.vertical, 12)
      if let selected = selected {
        Divider()
        actions(selected)
      }
    }.background(Ink.canvas)
      .overlay {
        if over {
          RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.accent, lineWidth: 3)
            .allowsHitTesting(false)
        }
      }
      .onDrop(of: [UTType.fileURL.identifier], isTargeted: $over, perform: m.drop)
      .sheet(item: $editor) { book in CardEditor(book, m) }
      .onChange(of: m.search) { _, _ in
        if let first = items.first, !items.contains(where: { $0.main.id == m.focusID }) {
          m.focusID = first.main.id
        }
      }
      .onAppear { m.refresh() }
  }
}
struct LibraryRoot: View {
  @StateObject var m = Model()
  @AppStorage(Language.key) private var english = false
  var body: some View {
    Group {
      if m.shelf { Shelf(m: m) } else { Studio(m: m) }
    }.id(english).frame(minWidth: 826, minHeight: 686).preferredColorScheme(.light).tint(Ink.accent)
      .disabled(!m.stageTitle.isEmpty)
      .overlay(alignment: .top) {
        if !m.toast.isEmpty && m.stageTitle.isEmpty {
          HStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
            Text(m.toast).lineLimit(2).truncationMode(.middle)
            Button {
              m.toast = ""
            } label: {
              Image(systemName: "xmark")
            }.buttonStyle(.plain)
          }.padding(.horizontal, 18).padding(.vertical, 12).foregroundStyle(.white).background(
            Ink.lettering, in: RoundedRectangle(cornerRadius: 12)
          ).shadow(color: .black.opacity(0.12), radius: 7, y: 3).padding(.top, 13).frame(
            maxWidth: 520)
        }
      }
      .overlay { if !m.stageTitle.isEmpty { ImportFeedback(m: m) } }
      .background {
        if #available(macOS 15.0, *), let job = m.translationJob {
          TranslationWorker(m: m, job: job).id(job.id)
        }
      }
      .onOpenURL { u in m.openRequestedFile(u) }
      .sheet(isPresented: $m.importComplete) { ImportComplete(m) }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in m.refresh() }
      .alert(
        tr("折页", "Zheye"),
        isPresented: Binding(get: { !m.notice.isEmpty }, set: { if !$0 { m.notice = "" } })
      ) {
        Button(tr("好", "OK")) { m.notice = "" }
      } message: {
        Text(m.notice)
      }
  }
}
