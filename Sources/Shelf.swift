import AppKit
import SwiftUI
import UniformTypeIdentifiers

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
  let selecting: Bool
  let size: CGFloat
  let select: () -> Void
  let send: () -> Void
  let edit: () -> Void
  let read: () -> Void
  let reformat: () -> Void
  let remove: () -> Void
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
          if selecting && !chosen {
            Circle().fill(.white).overlay(
              Circle().strokeBorder(Ink.muted.opacity(0.55), lineWidth: 1.4)
            )
            .frame(width: 23, height: 23).shadow(color: .black.opacity(0.09), radius: 2)
            .offset(x: 7, y: -7)
          } else if selecting && chosen {
            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(
              .white
            ).frame(width: 23, height: 23).background(Ink.accent, in: Circle()).overlay(
              Circle().stroke(.white, lineWidth: 1.6)
            ).offset(x: 7, y: -7)
          }
        }
      if hover && !selecting {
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
    return Group {
      if selecting {
        Button(action: select) { face.contentShape(Rectangle()) }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(hint))
          .accessibilityValue(chosen ? tr("已选", "Selected") : tr("未选", "Not selected"))
          .accessibilityAddTraits(chosen ? .isSelected : [])
      } else {
        face.contentShape(Rectangle()).onTapGesture { select() }
          .onHover { hover = $0 }.help(hint)
          .contextMenu {
            Button(tr("隔空投送 · ", "AirDrop · ") + b.caption, action: send)
            Button(tr("用 Apple 图书打开", "Open in Apple Books"), action: read)
            Divider()
            Button(
              tr("繁简转换或英译中 · 纯文字副本", "Convert or translate a text-only copy"), action: reformat)
            Button(tr("编辑书名与封面", "Edit book"), action: edit)
            Button(tr("在访达中显示", "Show in Finder")) {
              NSWorkspace.shared.activateFileViewerSelecting([b.url])
            }
            Divider()
            Button(role: .destructive, action: remove) {
              Label(tr("从书架删除…", "Remove from Shelf…"), systemImage: "trash")
            }
          }
          .accessibilityAction(named: Text(tr("从书架删除", "Remove from shelf"))) { remove() }
          .accessibilityLabel(Text(hint))
          .accessibilityAddTraits(.isButton)
          .accessibilityAction { select() }
          .accessibilityAction(named: Text(tr("隔空投送", "AirDrop"))) { send() }
      }
    }
  }
}
private struct ShelfActionStyle: ButtonStyle {
  enum Kind { case neutral, edit, danger, primary }
  let width: CGFloat
  var kind: Kind = .neutral
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    let primary = kind == .primary
    let background: Color = primary ? Ink.accent : (kind == .edit ? Ink.rose : Color.white)
    return configuration.label
      .font(.system(size: 13, weight: .medium)).lineLimit(1)
      .foregroundStyle(primary ? .white : (kind == .neutral ? Ink.word : Ink.accent))
      .frame(width: width, height: 38)
      .background(background, in: RoundedRectangle(cornerRadius: 9))
      .overlay {
        RoundedRectangle(cornerRadius: 9).strokeBorder(
          primary || kind == .edit
            ? Color.clear : (kind == .danger ? Ink.accent.opacity(0.22) : .black.opacity(0.14)))
      }
      .contentShape(Rectangle())
      .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.65 : 1)
  }
}
private struct Shelf: View {
  @ObservedObject var m: Model
  @AppStorage("compactEditions") private var group = true
  @AppStorage("titlesFirst") private var alpha = false
  @State private var editor: LibraryBook?
  @State private var batch = ShelfSelection()
  @State private var over = false
  @FocusState private var searching: Bool
  @FocusState private var shelfFocused: Bool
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
      Group {
        if m.trashUndo != nil && !m.toast.isEmpty {
          Label(m.toast, systemImage: "checkmark.circle.fill").foregroundStyle(Ink.accent)
            .lineLimit(1)
          Button {
            m.undoShelfTrash()
          } label: {
            Label(tr("撤销", "Undo"), systemImage: "arrow.uturn.backward")
              .fontWeight(.semibold).padding(.horizontal, 10).frame(height: 28)
              .background(Ink.rose, in: RoundedRectangle(cornerRadius: 7))
          }.buttonStyle(InkLink()).disabled(!m.canChangeShelf)
          Button {
            m.toast = ""
            m.trashUndo = nil
          } label: {
            Image(systemName: "xmark").frame(width: 22, height: 24)
          }.buttonStyle(.plain).accessibilityLabel(tr("关闭", "Dismiss"))
        } else {
          GiltRule().padding(.top, 3)
        }
      }.font(.system(size: 13))
      if m.scanning || m.importing { ProgressView().controlSize(.small) }
      Spacer()
      Toggle(tr("合并同书版本", "Group editions"), isOn: $group).toggleStyle(
        InkCheck()
      ).font(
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
    }.padding(.horizontal, 40).padding(.top, 19).padding(.bottom, 14)
  }
  func select(_ b: LibraryBook) {
    m.focusID = b.id
    searching = false
    shelfFocused = true
  }
  func clickBook(_ item: EditionGroup, list: [EditionGroup], selected: EditionGroup?) {
    let flags = NSEvent.modifierFlags
    if batch.active || flags.contains(.command) || flags.contains(.shift) {
      let visible = list.map { $0.main.stamp }
      if !batch.active, flags.contains(.shift), let selected, selected.main.stamp != item.main.stamp
      {
        batch.toggle(selected.main.stamp, visible: visible, range: false)
      }
      batch.toggle(item.main.stamp, visible: visible, range: flags.contains(.shift))
      searching = false
      shelfFocused = true
    } else {
      select(item.main)
    }
  }
  func beginDeletion(_ preselected: LibraryBook? = nil) {
    guard m.canChangeShelf, editor == nil else { return }
    searching = false
    shelfFocused = true
    batch = ShelfSelection(active: true)
    if let preselected { batch.selectAll([preselected.stamp]) }
  }

  func deleteSelected(_ list: [EditionGroup]) {
    guard batch.active, m.canChangeShelf else { return }
    let targets = batch.targets(in: list)
    guard let first = targets.first else { return }
    searching = false
    batch = ShelfSelection()
    m.trashEditions(targets, selected: first.id)
  }

  // The initial and committing Delete buttons share the same toolbar slot.
  private var toolWidth: CGFloat { english ? 100 : 86 }
  private var deleteWidth: CGFloat { english ? 124 : 110 }
  private var secondaryWidth: CGFloat { english ? 132 : 120 }
  private var primaryWidth: CGFloat { english ? 134 : 120 }

  private var cancelWidth: CGFloat { english ? 88 : 72 }
  private let shelfInset: CGFloat = 28
  private let standardInset: CGFloat = 13
  private let sectionGap: CGFloat = 14
  private let buttonGap: CGFloat = 10

  func batchActions(_ list: [EditionGroup]) -> some View {
    let chosen = batch.selected(in: list)
    let count = chosen.count
    let titles =
      chosen.prefix(3).map { $0.main.info.title }.joined(separator: " · ")
      + (count > 3 ? "…" : "")
    // Keep the Delete target aligned with its normal position, without painting the empty slots.
    let compactInset: CGFloat = 10
    let normalTail =
      shelfInset + standardInset + 2 * sectionGap + 1 + secondaryWidth + buttonGap + primaryWidth
    let trailingSpace = normalTail - buttonGap - cancelWidth - compactInset
    return HStack(spacing: buttonGap) {
      HStack(spacing: 10) {
        if chosen.isEmpty {
          Image(systemName: "hand.tap").font(.system(size: 17, weight: .medium))
            .foregroundStyle(Ink.accent)
          Text(tr("点封面选择要删除的书", "Select books to remove"))
            .font(.system(size: 14, weight: .medium))
        } else {
          HStack(spacing: -10) {
            ForEach(chosen.prefix(3)) { item in
              Jacket(info: item.main.info, width: 21)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(.white, lineWidth: 1))
                .accessibilityHidden(true)
            }
          }
          Text(titles).font(.system(size: 14, weight: .medium)).lineLimit(1)
            .truncationMode(.tail).help(titles)
        }
      }
      .foregroundStyle(Ink.word)
      .frame(width: english ? 218 : 206, alignment: .leading)
      Divider().frame(height: 22).padding(.horizontal, 2)
      Button(role: .destructive) {
        deleteSelected(list)
      } label: {
        Label(
          count == 0 ? tr("删除", "Delete") : tr("删除（\(count)）", "Delete (\(count))"),
          systemImage: "trash"
        )
        .monospacedDigit().minimumScaleFactor(0.82)
      }.buttonStyle(ShelfActionStyle(width: deleteWidth, kind: count == 0 ? .neutral : .primary))
        .keyboardShortcut(searching ? nil : KeyboardShortcut(.delete, modifiers: .command))
        .help(tr("将勾选的版本移到废纸篓", "Move checked editions to Trash"))
        .disabled(count == 0)
      Button(tr("取消", "Cancel")) { batch = ShelfSelection() }
        .buttonStyle(ShelfActionStyle(width: cancelWidth)).keyboardShortcut(.cancelAction)
    }
    .disabled(!m.canChangeShelf)
    .padding(.leading, 18).padding(.trailing, compactInset).frame(height: 56)
    .background(.white, in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.09)))
    .shadow(color: .black.opacity(0.065), radius: 8, y: 3)
    .padding(.trailing, trailingSpace)
    .frame(maxWidth: .infinity, minHeight: 68, alignment: .trailing)
    .padding(.bottom, 4)
  }
  func label(_ book: LibraryBook, _ list: [LibraryBook]) -> String {
    if list.filter({ $0.caption == book.caption }).count == 1 { return book.caption }
    let n = (list.firstIndex(where: { $0.id == book.id }) ?? 0) + 1
    return book.caption + " · " + book.modified.formatted(date: .numeric, time: .shortened) + "  #"
      + String(n)
  }
  func actions(_ item: EditionGroup) -> some View {
    let b = item.main
    return HStack(spacing: sectionGap) {
      HStack(spacing: 12) {
        Jacket(info: b.info, width: 30)
        VStack(alignment: .leading, spacing: 4) {
          Text(b.info.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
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
            }.labelsHidden().controlSize(.small).frame(maxWidth: 176)
              .help(tr("选择要编辑、删除或投送的版本", "Choose an edition to edit, remove or send"))
          } else {
            Text([b.info.author, b.caption].filter { !$0.isEmpty }.joined(separator: "  ·  "))
              .font(.caption).lineLimit(1).foregroundStyle(Ink.muted)
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading).help(b.info.title + " · " + b.info.author)
      HStack(spacing: 8) {
        Button {
          editor = b
        } label: {
          Label(tr("编辑", "Edit"), systemImage: "square.and.pencil")
        }.buttonStyle(ShelfActionStyle(width: toolWidth, kind: .edit))
          .help(tr("编辑书名、作者和封面", "Edit title, author and cover"))
        Button {
          beginDeletion()
        } label: {
          Label(tr("删除", "Delete"), systemImage: "trash")
        }.buttonStyle(ShelfActionStyle(width: deleteWidth, kind: .danger))
          .keyboardShortcut(searching ? nil : KeyboardShortcut(.delete, modifiers: .command))
          .help(tr("先勾选书籍，再点删除移到废纸篓", "Select books, then click Delete to move them to Trash"))
      }.disabled(!m.canChangeShelf || editor != nil)
      Divider().frame(width: 1, height: 22)
      HStack(spacing: buttonGap) {
        Button {
          m.direct(b, air: false)
        } label: {
          Label(tr("用图书打开", "Open in Books"), systemImage: "book")
        }.buttonStyle(ShelfActionStyle(width: secondaryWidth))
        Button {
          m.direct(b, air: true)
        } label: {
          Label(tr("隔空投送", "AirDrop"), systemImage: "airplayaudio")
        }.buttonStyle(ShelfActionStyle(width: primaryWidth, kind: .primary))
          .keyboardShortcut("d", modifiers: [.command, .shift])
          .help(tr("投送「", "AirDrop “") + b.info.title + tr("」", "” ") + b.caption)
      }
    }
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
                item: item,
                chosen: batch.active ? batch.stamps.contains(b.stamp) : item.id == selected?.id,
                selecting: batch.active, size: size,
                select: { clickBook(item, list: list, selected: selected) },
                send: { m.direct(b, air: true) },
                edit: {
                  select(b)
                  editor = b
                }, read: { m.direct(b, air: false) }, reformat: { m.load(b.url, shelfBook: b) },
                remove: { beginDeletion(b) })
            }
            if !batch.active {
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
            }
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
      if batch.active {
        batchActions(list)
      } else if let selected {
        actions(selected)
          .padding(.horizontal, standardInset).frame(height: 68)
          .background(Color(.sRGB, white: 0.98, opacity: 1), in: RoundedRectangle(cornerRadius: 12))
          .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.black.opacity(0.065)))
          .padding(.horizontal, shelfInset).padding(.bottom, 4)
      }
      grid(list, selected)
        .focusable(selected != nil)
        .focused($shelfFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { key in
          guard shelfFocused, !searching, let selected else { return .ignored }
          if key.modifiers.contains(.command) && key.characters.lowercased() == "a" {
            batch.selectAll(list.map { $0.main.stamp })
            return .handled
          }
          guard
            key.modifiers.intersection([.command, .option, .control]).isEmpty,
            key.key == .delete || key.key == .deleteForward || key.characters == "\u{7f}"
              || key.characters == "\u{08}"
          else { return .ignored }
          if !batch.active { beginDeletion(selected.main) }
          return .handled
        }
      HStack(spacing: 12) {
        Label(
          tr("本机书架 · 投送包含书名与封面", "Local shelf · AirDrop includes title and cover"),
          systemImage: "lock.fill")
        Spacer()
        Button {
          if let folder = try? localFolder() { NSWorkspace.shared.open(folder) }
        } label: {
          Label(tr("在访达中查看", "Show in Finder"), systemImage: "folder")
        }.buttonStyle(.plain)
      }.font(.caption).foregroundStyle(Ink.muted).frame(height: 40).padding(.horizontal, 34)
    }.background(Ink.canvas)
      .overlay {
        if over {
          RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.accent, lineWidth: 3)
            .allowsHitTesting(false)
        }
      }
      .onDrop(of: [UTType.fileURL.identifier], isTargeted: $over, perform: m.drop)
      .onChange(of: list.map { $0.main.stamp }) { _, visible in
        if batch.active { batch.filter(visible) }
      }
      .sheet(item: $editor) { book in CardEditor(book, m) }
      .onChange(of: m.search) { _, _ in
        guard !batch.active else { return }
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
        if !m.toast.isEmpty && m.stageTitle.isEmpty && (!m.shelf || m.trashUndo == nil) {
          HStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
            Text(m.toast).lineLimit(2).truncationMode(.middle)
            if m.trashUndo != nil {
              Button(tr("撤销", "Undo")) { m.undoShelfTrash() }
                .buttonStyle(.plain).fontWeight(.semibold).underline()
                .disabled(!m.canChangeShelf)
            }
            Button {
              m.toast = ""
              m.trashUndo = nil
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
