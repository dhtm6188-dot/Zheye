import AppKit
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// The original EPUB stays unchanged. Create a separate shareable copy in the container.
private func transferDirectory() throws -> URL {
  var base = try FileManager.default.url(
    for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true
  ).appendingPathComponent("BookDelivery.noindex", isDirectory: true)
  guard base.resolvingSymlinksInPath().path == base.path else {
    throw Failure(tr("无法使用本地投送目录。", "The local transfer folder is unavailable."))
  }
  try FileManager.default.createDirectory(
    at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  var flags = URLResourceValues()
  flags.isExcludedFromBackup = true
  try base.setResourceValues(flags)
  return base
}
func clearOldCopies() {
  guard let base = try? transferDirectory(),
    let list = try? FileManager.default.contentsOfDirectory(
      at: base, includingPropertiesForKeys: [.contentModificationDateKey, .isSymbolicLinkKey])
  else { return }
  for f in list
  where f.lastPathComponent.count == 64 && f.lastPathComponent.allSatisfy({ $0.isHexDigit }) {
    guard
      let v = try? f.resourceValues(forKeys: [.contentModificationDateKey, .isSymbolicLinkKey]),
      v.isSymbolicLink == false, let d = v.contentModificationDate, d.timeIntervalSinceNow < -86400
    else { continue }
    try? FileManager.default.removeItem(at: f)
  }
}
@MainActor func coverJPEG(_ b: BookInfo) throws -> Data {
  let content = Jacket(info: b, width: 350).background(Color.white).environment(
    \.colorScheme, .light)
  let renderer = ImageRenderer(content: content)
  renderer.scale = 4
  renderer.isOpaque = true
  guard let cg = renderer.cgImage,
    let ctx = CGContext(
      data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else { throw Failure(tr("书架封面绘制失败。", "Could not render the cover.")) }
  ctx.setFillColor(CGColor(gray: 1, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
  ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
  guard let img = ctx.makeImage(),
    let data = NSBitmapImageRep(cgImage: img).representation(
      using: .jpeg, properties: [.compressionFactor: 0.94]), data.count > 0
  else { throw Failure(tr("封面编码失败。", "Could not encode the cover.")) }
  return data
}
extension XMLElement {
  fileprivate func children(named key: String) -> [XMLElement] {
    (children ?? []).compactMap { $0 as? XMLElement }.filter { $0.localName == key }
  }
  fileprivate func attr(_ key: String) -> String { attribute(forName: key)?.stringValue ?? "" }
  fileprivate func put(_ key: String, _ value: String) {
    if let a = attribute(forName: key) {
      a.stringValue = value
    } else {
      addAttribute(XMLNode.attribute(withName: key, stringValue: value) as! XMLNode)
    }
  }
  fileprivate func sibling(_ tag: String) -> XMLElement {
    let prefix = self.prefix ?? ""
    return XMLElement(name: prefix.isEmpty ? tag : prefix + ":" + tag)
  }
}
private func parsedXML(_ data: Data) throws -> XMLDocument {
  guard let text = String(data: data, encoding: .utf8),
    !text.localizedCaseInsensitiveContains("<!ENTITY")
  else { throw Failure(tr("书目格式不受支持，未投送。", "Unsupported metadata. Nothing was sent.")) }
  return try XMLDocument(
    data: data, options: [.nodeLoadExternalEntitiesNever, .nodePreserveWhitespace])
}
private func updatePackage(
  _ data: Data, _ info: BookInfo, _ filename: String, _ id: String, _ key: String
) throws -> (Data, Bool) {
  let doc = try parsedXML(data)
  guard let root = doc.rootElement(), let meta = root.children(named: "metadata").first,
    let list = root.children(named: "manifest").first
  else { throw Failure(tr("无法读取 EPUB 书目。", "Could not read the EPUB metadata.")) }
  let is3 = root.attr("version").hasPrefix("3")
  let dc = "http://purl.org/dc/elements/1.1/"
  func putDC(_ name: String, _ text: String) {
    let old = meta.children(named: name)
    if old.count == 1 && old.first?.stringValue == text { return }
    let ids = Set(old.map { "#" + $0.attr("id") }.filter { $0 != "#" })
    for v in meta.children(named: "meta") where ids.contains(v.attr("refines")) { v.detach() }
    for child in old { child.detach() }
    guard !text.isEmpty else { return }
    let node = XMLElement(name: "dc:" + name)
    node.addNamespace(XMLNode.namespace(withName: "dc", stringValue: dc) as! XMLNode)
    node.stringValue = text
    meta.addChild(node)
  }
  putDC("title", info.title)
  putDC("creator", info.author)
  for node in meta.children(named: "meta") {
    if node.attr("name").lowercased() == "cover" { node.detach() }
    if node.attr("property") == "dcterms:modified" {
      node.stringValue = ISO8601DateFormatter().string(from: Date())
    }
  }
  let cover = meta.sibling("meta")
  cover.put("name", "cover")
  cover.put("content", id)
  meta.addChild(cover)
  for item in list.children(named: "item") {
    let original = item.attr("properties").split(whereSeparator: { $0.isWhitespace })
    if original.contains("cover-image") {
      let rest = original.filter { $0 != "cover-image" }.joined(separator: " ")
      if rest.isEmpty {
        item.removeAttribute(forName: "properties")
      } else {
        item.put("properties", rest)
      }
    }
  }
  let item = list.sibling("item")
  item.put("id", id)
  item.put("href", filename)
  item.put("media-type", "image/jpeg")
  if is3 { item.put("properties", "cover-image") }
  list.addChild(item)
  // Keep a stable identity for the same export, but let Books distinguish it from the old numbered edition.
  let oldID = root.attr("unique-identifier")
  if is3, !key.isEmpty, !oldID.isEmpty,
    let old = meta.children(named: "identifier").first(where: { $0.attr("id") == oldID }),
    old.stringValue?.lowercased().hasPrefix("urn:uuid:") == true
  {
    let h = String(key.prefix(32))
    var chars = Array(h)
    chars[12] = "4"
    chars[16] = "a"
    let blocks = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(chars[$0]) }
    old.stringValue = "urn:uuid:" + blocks.joined(separator: "-")
  }
  doc.characterEncoding = "UTF-8"
  return (doc.xmlData(options: [.nodeCompactEmptyElement]), is3)
}
// Only remove markup from the old Zheye template. Imported EPUBs keep their own scripts.
enum LegacyPalette {
  static let script = "OPS/paper.js"
  static let item = #"<item id="palette" href="paper.js" media-type="application/javascript"/>"#
  static func matches(_ archive: Archive, opf: Data) -> Bool {
    guard let js = archive.read(script, limit: 65536) else { return false }
    return String(decoding: js, as: UTF8.self).contains("zheye.palette.")
      && String(decoding: opf, as: UTF8.self).contains(item)
  }

  static func clean(_ data: Data, file: String) throws -> Data {
    guard ["OPS/package.opf", "OPS/style.css"].contains(file) ||
      file.range(of: #"^OPS/c[0-9]+\.xhtml$"#, options: .regularExpression) != nil
    else { return data }
    let error = Failure(tr("无法识别旧版排版，原书未改动。", "Unknown legacy layout. Original unchanged."))
    guard var text = String(data: data, encoding: .utf8) else { throw error }
    switch file {
    case "OPS/package.opf":
      text = text.replacingOccurrences(of: item, with: "")
        .replacingOccurrences(of: #" properties="scripted""#, with: "")
    case "OPS/style.css":
      guard let start = text.range(of: "\n.zy-controls {") else { throw error }
      text.removeSubrange(start.lowerBound...)
    default:
      text = text.replacingOccurrences(of: #"<script type="text/javascript" src="paper.js"></script>"#, with: "")
        .replacingOccurrences(of: #"(?s)<div class="zy-controls"[^>]*>.*?</div>"#, with: "", options: .regularExpression)
      guard !text.contains(#"class="zy-controls""#), !text.contains(#"src="paper.js""#) else { throw error }
    }
    return Data(text.utf8)
  }
}

func makeDelivery(_ b: LibraryBook, jpeg: Data) throws -> URL {
  guard b.url.pathExtension.lowercased() == "epub", bookStamp(b.url) == b.stamp else {
    throw Failure(tr("文件有变动，请刷新书架。", "The file has changed. Refresh your shelf."))
  }
  let fs = FileManager.default
  var hash = SHA256()
  for v in ["cover-v2", b.stamp, b.info.title, b.info.author, b.info.edition, b.generated ? "paper-1" : "unified-1"] {
    hash.update(data: Data(v.utf8))
    hash.update(data: Data([0]))
  }
  hash.update(data: jpeg)
  let key = hash.finalize().map { String(format: "%02x", $0) }.joined()
  let dir = try transferDirectory().appendingPathComponent(key, isDirectory: true)
  guard dir.resolvingSymlinksInPath().path == dir.path else {
    throw Failure(tr("投送目录不可用。", "The transfer folder is unavailable."))
  }
  try fs.createDirectory(
    at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  let bad = CharacterSet(charactersIn: "/\\:*?<>|\"").union(.controlCharacters)
  var name = b.info.title.components(separatedBy: bad).joined(separator: " ").trimmingCharacters(
    in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
  while name.utf8.count > 175 { name.removeLast() }
  guard !name.isEmpty else {
    throw Failure(tr("请先在书架上填写书名。", "Please add a title to the book first."))
  }
  let target = dir.appendingPathComponent(name + ".epub")
  if fs.fileExists(atPath: target.path),
    (try? target.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false,
    let previous = try? bookInfo(target), previous.cover != nil, previous.title == b.info.title
  {
    return target
  }
  let z = try Archive(b.url)
  guard z.entries["META-INF/encryption.xml"] == nil && z.entries["META-INF/signatures.xml"] == nil
  else {
    throw Failure(
      tr(
        "此书含加密资源或数字签名，无法安全改写。原件未改动。",
        "The EPUB contains encrypted resources or a signature. The original was left unchanged."))
  }
  guard let path = BookXML(z.read("META-INF/container.xml"))?.opf,
    let raw = z.read(path), let original = BookXML(raw)
  else { throw Failure(tr("无法读取 EPUB 的书目信息。", "Cannot load book information from this EPUB.")) }
  let coverID = "zheye-" + key.prefix(12)
  let image = coverID + ".jpg"
  let coverPath = member(path, image)
  let legacy = b.generated && path == "OPS/package.opf" && LegacyPalette.matches(z, opf: raw)
  let metadata = legacy ? try LegacyPalette.clean(raw, file: path) : raw
  // Give the cleaned edition its own ID so that Books can keep the annotated original.
  let (opf, _) = try updatePackage(metadata, b.info, image, coverID, b.generated && !legacy ? "" : key)
  let parsed = BookXML(opf)
  guard parsed?.title == b.info.title, parsed?.author == b.info.author,
    parsed?.spine == original.spine
  else {
    throw Failure(tr("书名或目录校验失败，已停止投送。", "Title or navigation check failed. Nothing was sent."))
  }
  let ncx = Set(
    original.href.values.filter { $0.lowercased().hasSuffix(".ncx") }.map { member(path, $0) })
  let package = try parsedXML(opf)
  let root = package.rootElement()
  let uidName = root?.attr("unique-identifier") ?? ""
  let newUID = root?.children(named: "metadata").first?.children(named: "identifier").first {
    $0.attr("id") == uidName
  }?.stringValue
  var zip = EpubContainer()
  try zip.add("mimetype", "application/epub+zip")
  for file in z.entries.keys.sorted()
  where file != "mimetype" && !file.hasSuffix("/") && file != coverPath {
    guard !file.hasPrefix("/"), !file.split(separator: "/").contains(".."), !file.contains("\\")
    else { throw Failure(tr("EPUB 内部路径异常，未投送。", "Invalid EPUB path. Nothing was sent.")) }
    if legacy && file == LegacyPalette.script { continue }
    if file == path {
      try zip.add(file, opf)
      continue
    }
    if z.entries[file]?.length == 0 {
      try zip.add(file, Data())
      continue
    }
    guard let content = z.read(file, limit: 96_000_000) else {
      throw Failure(
        tr("EPUB 中有损坏或过大的资源，未投送。", "A resource is damaged or too large. Nothing was sent."))
    }
    if ncx.contains(file) {
      let d = try parsedXML(content)
      if let root = d.rootElement() {
        root.children(named: "docTitle").first?.children(named: "text").first?.stringValue =
          b.info.title
        if let id = newUID {
          for node in root.children(named: "head").first?.children(named: "meta") ?? []
          where node.attr("name") == "dtb:uid" { node.put("content", id) }
        }
      }
      try zip.add(file, d.xmlData(options: .nodeCompactEmptyElement))
    } else {
      try zip.add(file, legacy ? LegacyPalette.clean(content, file: file) : content)
    }
  }
  try zip.add(coverPath, jpeg)
  let work = dir.appendingPathComponent("." + UUID().uuidString + ".part")
  defer { try? fs.removeItem(at: work) }
  try zip.close().write(to: work, options: .withoutOverwriting)
  try fs.setAttributes([.posixPermissions: 0o600], ofItemAtPath: work.path)
  let check = try Archive(work)
  guard check.read(coverPath, limit: 16_000_000) == jpeg,
    let verified = BookXML(check.read(path)), verified.title == b.info.title,
    verified.spine == original.spine,
    verified.cover == image || verified.href[verified.legacy] == image
  else { throw Failure(tr("封面校验失败，没有发送文件。", "Cover verification failed. Nothing was sent.")) }
  if fs.fileExists(atPath: target.path) {
    _ = try fs.replaceItemAt(target, withItemAt: work)
  } else {
    try fs.moveItem(at: work, to: target)
  }
  return target
}

func isDownloaded(_ url: URL) throws -> Bool {
  let props = try url.resourceValues(forKeys: [
    .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .isRegularFileKey,
  ])
  guard props.isRegularFile == true else {
    throw Failure(tr("请选择一个有效的书籍文件。", "Choose a valid book file."))
  }
  if props.isUbiquitousItem == true {
    if props.ubiquitousItemDownloadingStatus == .current
      || props.ubiquitousItemDownloadingStatus == .downloaded
    {
      return true
    }
    throw Failure(
      tr(
        "这份文件还在 iCloud，尚未下载到 Mac。请在访达下载文件后重新导入。折页不会主动下载或上传书籍。",
        "This file is still in iCloud. Download it in Finder before importing. Zheye does not fetch or upload books."
      ))
  }
  if url.resolvingSymlinksInPath().path.contains("/Library/CloudStorage/") {
    throw Failure(
      tr(
        "文件位于第三方网盘。请先放到未同步的本机文件夹再导入。",
        "Move the file out of the cloud drive into an unsynced local folder first."))
  }
  return false
}

struct BooksAfterAirDrop: View {
  static let key = "openInMacBooksAfterAirDrop"
  @AppStorage(Self.key) private var enabled = false
  @State private var ask = false

  var body: some View {
    Toggle(
      tr("投送后也用 Mac「图书」打开", "Also open in Books on Mac after AirDrop"),
      isOn: Binding(get: { enabled }, set: { value in
        if value { ask = true } else { enabled = false }
      })
    )
    .toggleStyle(InkCheck()).font(.system(size: 12, weight: .medium))
    .help(tr("对之后的投送生效。Apple 图书的同步由 iCloud 设置决定。",
             "Applies to future transfers. Apple Books sync depends on iCloud settings."))
    .alert(tr("投送后也在 Mac 上打开？", "Open in Books on Mac after AirDrop?"), isPresented: $ask) {
      Button(tr("取消", "Cancel"), role: .cancel) {}
      Button(tr("开启", "Enable")) { enabled = true }
    } message: {
      Text(tr(
        "今后每次隔空投送完成后，折页会将同一份 EPUB 交给 Mac「图书」。如果已开启「图书」的 iCloud 同步，书籍和阅读信息可能会上传到 iCloud。折页不会更改系统设置。",
        "After each successful AirDrop, Zheye will open the same EPUB in Apple Books. If iCloud sync is enabled for Books, Apple may upload books and reading activity. Zheye will not change your system settings."))
    }
  }
}

final class TransferFeedback: NSObject, NSSharingServiceDelegate {
  private weak var model: Model?
  private let service: NSSharingService
  private let booksCopy: URL?
  private let open: (URL) -> Void

  init(_ model: Model, service: NSSharingService, copy: URL, open: @escaping (URL) -> Void) {
    self.model = model
    self.service = service
    self.open = open
    // Bind this opt-in to this transfer, even if the shelf selection changes.
    booksCopy = UserDefaults.standard.bool(forKey: BooksAfterAirDrop.key) ? copy : nil
    super.init()
    model.transfers[ObjectIdentifier(service)] = self
    service.delegate = self
  }

  func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
    finish(sharingService, error: nil)
  }

  func sharingService(
    _ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error
  ) {
    finish(sharingService, error: error)
  }

  private func finish(_ sender: NSSharingService, error: Error?) {
    DispatchQueue.main.async {
      let key = ObjectIdentifier(sender)
      guard sender === self.service, let model = self.model, model.transfers[key] === self else { return }
      model.transfers[key] = nil
      sender.delegate = nil
      if let error {
        if (error as NSError).code == NSUserCancelledError {
          model.report(tr("投送已取消，书籍仍在书架。", "AirDrop canceled. Your book is still on the shelf."))
        } else {
          model.notice = tr(
            "没有完成投送。请确认两台设备已开启无线局域网、蓝牙和隔空投送，再试一次。",
            "Transfer failed. Check Wi-Fi, Bluetooth and AirDrop on both devices.")
        }
        return
      }
      if let copy = self.booksCopy, UserDefaults.standard.bool(forKey: BooksAfterAirDrop.key) {
        model.report(tr("投送完成，正在用 Mac「图书」打开。", "AirDrop finished. Opening in Books on Mac."))
        self.open(copy)
      } else {
        model.report(tr("系统已完成共享操作。请在手机上确认接收。", "Sharing finished. Check your receiving device."))
      }
    }
  }
}
extension Model {
  func report(_ text: String, undo: ShelfTrash? = nil) {
    trashUndo = undo
    let id = UUID()
    toastID = id
    toast = text
    DispatchQueue.main.asyncAfter(deadline: .now() + (undo == nil ? 5 : 12)) {
      if self.toastID == id { self.toast = ""; self.trashUndo = nil }
    }
  }
  func busyAlert() {
    notice = tr("还有文件正在处理。请等进度完成，或先取消当前任务。", "Wait for the current task or cancel it first.")
  }
  func failImport(_ text: String) {
    working = false
    importing = false
    stageTitle = ""
    toast = ""
    message = tr("本次导入没有完成", "Import incomplete")
    notice = text
  }
  func openRequestedFile(_ f: URL) {
    guard !importComplete else {
      notice = tr("请先处理当前的解析结果。", "Finish reviewing the current book first.")
      return
    }
    if working && stageTitle.isEmpty && !ready {
      task?.cancel()
      generation += 1
      working = false
    }
    importBook(f)
  }
  func drop(_ providers: [NSItemProvider]) -> Bool {
    guard providers.count == 1, let item = providers.first else {
      notice = tr("请每次拖入一本书。", "Drop one book at a time.")
      return true
    }
    guard !working && !importing && !sending else {
      busyAlert()
      return true
    }
    let type = UTType.fileURL.identifier
    guard item.hasItemConformingToTypeIdentifier(type) else {
      notice = tr(
        "请从访达拖入 EPUB、PDF 或 TXT，也可以点『导入书籍』选择文件。",
        "Drag an EPUB, PDF or TXT from Finder or click Import.")
      return true
    }
    importing = true
    stageTitle = tr("读取拖入的文件", "Reading dropped file")
    message = tr("正在获取本机文件路径", "Locating the file")
    toast = ""
    let id = UUID()
    pendingDrop = id
    DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
      if self.pendingDrop == id {
        self.pendingDrop = nil
        self.failImport(
          tr(
            "未能读取拖入的文件。请点『导入书籍』重新选择。", "Cannot access the dropped file. Click Import to try again.")
        )
      }
    }
    item.loadItem(forTypeIdentifier: type, options: nil) { raw, _ in
      let location: URL?
      if let u = raw as? URL {
        location = u
      } else if let d = raw as? Data {
        location = URL(dataRepresentation: d, relativeTo: nil)
      } else if let s = raw as? String {
        location = URL(string: s)
      } else {
        location = nil
      }
      DispatchQueue.main.async {
        guard self.pendingDrop == id else { return }
        self.pendingDrop = nil
        self.importing = false
        self.stageTitle = ""
        guard let f = location, f.isFileURL else {
          self.failImport(
            tr("未读到本地文件。请从访达拖入，或点『导入书籍』。", "No local file found. Drag from Finder or click Import.")
          )
          return
        }
        self.importBook(f)
      }
    }
    return true
  }
  func prepareDelivery(_ file: URL, air: Bool, info: BookInfo? = nil) {
    guard !sending && !importing && !working else {
      busyAlert()
      return
    }
    guard accepts(file) else {
      refresh()
      notice = tr("找不到这本书。请刷新书架后重试。", "Book not found. Refresh the shelf and try again.")
      return
    }
    var card = catalog.first(where: { $0.url == file }) ?? readCard(file)
    if let info = info { card.info = info }
    guard !card.info.title.isEmpty, card.info.title != "未命名书籍" else {
      notice = tr("请先点书架底部的编辑按钮，填写书名。", "Use the edit button at the bottom to add a title first.")
      return
    }
    let target = card
    sending = true
    toast = ""
    stageTitle = air ? tr("准备隔空投送", "Preparing AirDrop") : tr("准备用图书打开", "Preparing for Books")
    message = tr("正在写入书名、作者和封面", "Adding the title, author and cover")
    activityName = target.info.title + " · " + target.caption
    Task { @MainActor in
      do {
        let image = try coverJPEG(target.info)
        self.shelfQueue.async {
          do {
            let output = try makeDelivery(target, jpeg: image)
            DispatchQueue.main.async {
              self.sending = false
              self.stageTitle = ""
              self.message = ""
              if air { self.launchShare(output) } else { self.launchBooks(output) }
            }
          } catch {
            DispatchQueue.main.async {
              self.sending = false
              self.stageTitle = ""
              self.message = ""
              self.notice =
                tr("未能制作带封面的 EPUB。", "Could not prepare the EPUB. ") + error.localizedDescription
            }
          }
        }
      } catch {
        self.sending = false
        self.stageTitle = ""
        self.message = ""
        self.notice = error.localizedDescription
      }
    }
  }
  func launchBooks(_ copy: URL, activate: Bool = true) {
    let books = URL(fileURLWithPath: "/System/Applications/Books.app", isDirectory: true)
    guard FileManager.default.fileExists(atPath: books.path) else {
      notice = tr("未找到 Apple 图书，没有打开文件。", "Apple Books was not found.")
      return
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = activate
    NSWorkspace.shared.open(
      [copy], withApplicationAt: books, configuration: configuration
    ) { _, error in
      DispatchQueue.main.async {
        if error != nil {
          self.notice = tr(
            "Apple 图书未能打开这份 EPUB。原文件仍在书架。",
            "Apple Books could not open the file. The original is still on the shelf.")
        }
      }
    }
  }
  func launchShare(_ copy: URL) {
    guard let service = NSSharingService(named: .sendViaAirDrop),
      service.canPerform(withItems: [copy])
    else {
      notice = tr(
        "系统暂时无法投送，已在访达选中带封面的副本。可右键选择『共享 → 隔空投送』。",
        "AirDrop is unavailable. In Finder, right-click the selected copy and choose Share → AirDrop."
      )
      NSWorkspace.shared.activateFileViewerSelecting([copy])
      return
    }
    _ = TransferFeedback(self, service: service, copy: copy) { [weak self] url in
      self?.launchBooks(url, activate: false)
    }
    service.perform(withItems: [copy])
  }
}

struct ImportFeedback: View {
  @ObservedObject var m: Model
  var body: some View {
    ZStack {
      Color.black.opacity(0.16).ignoresSafeArea()
      VStack(spacing: 14) {
        Image(systemName: m.sending ? "airplayaudio" : "book.closed.fill").font(.system(size: 25))
          .foregroundStyle(Ink.accent)
        Text(m.stageTitle).font(.system(size: 19, weight: .semibold))
        Text(m.activityName).font(.system(size: 13)).foregroundStyle(Ink.muted).lineLimit(1)
          .truncationMode(.middle)
        if m.importing || m.sending || m.value <= 0 {
          ProgressView().controlSize(.small)
        } else {
          ProgressView(value: min(1, max(m.value, 0))).tint(Ink.accent)
        }
        Text(m.message).font(.system(size: 13)).monospacedDigit().multilineTextAlignment(.center)
        if m.working && !m.sending {
          Button(m.cancel.isCancelled ? tr("正在取消…", "Canceling…") : tr("取消", "Cancel")) {
            m.cancel.cancel()
            m.message = tr("当前页处理完后将停止", "Stopping after this page")
          }.buttonStyle(InkLink())
        }
      }.padding(.horizontal, 32).padding(.vertical, 26).frame(width: 376).background(
        .white, in: RoundedRectangle(cornerRadius: 18)
      ).shadow(color: .black.opacity(0.15), radius: 24, y: 12)
    }.contentShape(Rectangle())
  }
}
struct ImportComplete: View {
  @ObservedObject var m: Model
  @State var info: BookInfo
  init(_ model: Model) {
    m = model
    _info = State(initialValue: model.details ?? BookInfo(title: model.name))
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 10) {
        Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Ink.accent)
        Text(tr("解析完成", "Ready to review")).font(.system(size: 21, weight: .semibold))
        Spacer()
        Button {
          finish(0)
        } label: {
          Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(Ink.muted)
        }.buttonStyle(.plain).help(tr("返回排版", "Back to Layout"))
      }
      HStack(alignment: .top, spacing: 22) {
        Jacket(info: info, width: 126)
        VStack(alignment: .leading, spacing: 6) {
          Text(tr("书名", "Title")).font(.caption).foregroundStyle(Ink.muted)
          TextField(tr("输入书名", "Enter a title"), text: $info.title).textFieldStyle(.roundedBorder)
            .controlSize(.large)
          Text(tr("作者", "Author")).font(.caption).foregroundStyle(Ink.muted)
          TextField(tr("作者（可选）", "Author (optional)"), text: $info.author).textFieldStyle(
            .roundedBorder
          ).controlSize(.large)
          Text(m.info).foregroundStyle(Ink.muted).font(.system(size: 12)).padding(.top, 6)
          Text(tr("手机排版预览约 \(m.length) 页", "Preview · about \(m.length) pages")).font(
            .system(size: 12)
          ).foregroundStyle(Ink.muted)
        }.frame(width: 318)
      }
      TextOptions(m: m) {
        finish(0)
        if m.isTranslation { m.setChinese(m.chineseMode) } else { m.startEnglish() }
      }.frame(width: 466)
      .onChange(of: m.details) { old, updated in
        guard let updated else { return }
        if info.title == old?.title { info.title = updated.title }
        if info.author == old?.author { info.author = updated.author }
        info.subtitle = updated.subtitle
        info.cover = updated.cover
      }
      if m.fromCloud {
        Label(
          tr(
            "源文件位于 iCloud。折页只读已下载的内容，成品保存在本机。",
            "Reading a downloaded iCloud file. Your new EPUB stays on this Mac."),
          systemImage: "icloud"
        ).font(.caption).foregroundStyle(Ink.muted)
      }
      if m.complexFile {
        Label(
          tr(
            "检测到公式或特殊字符，普通重排可能不完整。建议先预览。", "Complex symbols found. Check the preview before saving."
          ), systemImage: "exclamationmark.triangle"
        ).font(.caption).foregroundStyle(Color(red: 0.59, green: 0.30, blue: 0.07))
      }
      VStack(alignment: .leading, spacing: 9) {
        BooksAfterAirDrop()
        Text(tr("投送包含书名、作者、封面和章节目录。", "AirDrop includes title, author, cover and chapter navigation."))
          .font(.caption).foregroundStyle(Ink.muted)
      }
      Divider()
      HStack {
        Button(tr("调整排版", "Layout")) { finish(0) }.buttonStyle(InkLink())
        Spacer()
        Button(tr("保存到书架", "Save to shelf")) { finish(1) }.controlSize(.large)
        Button(tr("保存并投送", "Save & AirDrop")) { finish(2) }.buttonStyle(InkPrimary()).controlSize(
          .large)
      }.disabled(m.working || info.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }.padding(26).background(.white).tint(Ink.accent).interactiveDismissDisabled().disabled(m.working)
  }
  func finish(_ action: Int) {
    info.title = info.title.trimmingCharacters(in: .whitespacesAndNewlines)
    info.author = info.author.trimmingCharacters(in: .whitespacesAndNewlines)
    if !info.title.isEmpty {
      m.acceptEdits(info)
    }
    m.importComplete = false
    if action > 0 { m.save(air: action == 2) }
  }
}
