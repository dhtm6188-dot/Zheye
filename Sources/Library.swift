import AppKit
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import zlib

// Read only the container, package, title page and cover. Never extract archive paths to disk.
extension Data {
  fileprivate func u16(_ n: Int) -> Int { Int(self[n]) | Int(self[n + 1]) << 8 }
  fileprivate func u32(_ n: Int) -> Int { u16(n) | u16(n + 2) << 16 }
}
struct Archive {
  struct Entry { var offset: Int, stored: Int, length: Int, method: Int, crc: Int }
  let data: Data
  var entries = [String: Entry]()
  init(_ url: URL) throws {
    let bad = Failure(tr("这份 EPUB 的封装无法读取。", "Cannot read this EPUB archive."))
    let size = (try url.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
    guard size >= 22 && size < 2_147_483_648 else { throw bad }
    data = try Data(contentsOf: url, options: .mappedIfSafe)
    guard data.count >= 22,
      let end = stride(from: data.count - 22, through: max(0, data.count - 65557), by: -1).first(
        where: { data.u32($0) == 0x0605_4b50 && $0 + 22 + data.u16($0 + 20) == data.count })
    else { throw bad }
    var p = data.u32(end + 16)
    for _ in 0..<data.u16(end + 10) {
      guard p + 46 <= end, data.u32(p) == 0x0201_4b50 else { throw bad }
      let k = p + 46 + data.u16(p + 28)
      guard k <= end else { throw bad }
      let name = String(decoding: data[p + 46..<k], as: UTF8.self)
      entries[name] = Entry(
        offset: data.u32(p + 42), stored: data.u32(p + 20), length: data.u32(p + 24),
        method: data.u16(p + 10), crc: data.u32(p + 16))
      p = k + data.u16(p + 30) + data.u16(p + 32)
    }
  }
  func read(_ path: String, limit: Int = 3_000_000) -> Data? {
    guard let f = entries[path], f.length > 0, f.length <= limit, f.stored <= limit + 65536,
      f.offset + 30 <= data.count, data.u32(f.offset) == 0x0403_4b50,
      data.u16(f.offset + 6) & 1 == 0
    else { return nil }
    let a = f.offset + 30 + data.u16(f.offset + 26) + data.u16(f.offset + 28)
    guard a + f.stored <= data.count else { return nil }
    var result = Data()
    if f.method == 0 && f.length == f.stored {
      result = data.subdata(in: a..<a + f.stored)
    } else if f.method == 8 && f.stored > 0 {
      var zs = z_stream()
      guard inflateInit2_(&zs, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
      else { return nil }
      defer { inflateEnd(&zs) }
      result = Data(count: f.length)
      let ok = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Bool in
        result.withUnsafeMutableBytes { (dest: UnsafeMutableRawBufferPointer) -> Bool in
          zs.next_in = UnsafeMutablePointer(
            mutating: bytes.bindMemory(to: UInt8.self).baseAddress!.advanced(by: a))
          zs.avail_in = UInt32(f.stored)
          zs.next_out = dest.bindMemory(to: UInt8.self).baseAddress!
          zs.avail_out = UInt32(f.length)
          return inflate(&zs, Z_FINISH) == Z_STREAM_END && zs.total_out == f.length
        }
      }
      if !ok { return nil }
    } else {
      return nil
    }
    let crc = result.withUnsafeBytes {
      Int(crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, UInt32(f.length)))
    }
    return crc == f.crc ? result : nil
  }
}
private func tidy(_ value: String) -> String {
  value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
final class BookXML: NSObject, XMLParserDelegate {
  var opf = "", title = "", author = "", cover = "", legacy = ""
  var href = [String: String](), spine = [String](), lines = [String](), images = [String]()
  private var key = "", text = "", depth = 0, at = 0
  init?(_ data: Data?) {
    guard let data = data, let raw = String(data: data, encoding: .utf8),
      !raw.localizedCaseInsensitiveContains("<!ENTITY")
    else { return nil }
    super.init()
    let parser = XMLParser(data: data)
    parser.shouldProcessNamespaces = true
    parser.shouldResolveExternalEntities = false
    parser.externalEntityResolvingPolicy = .never
    parser.delegate = self
    guard parser.parse() else { return nil }
  }
  func parser(
    _ parser: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?,
    attributes a: [String: String] = [:]
  ) {
    depth += 1
    if depth > 96 {
      parser.abortParsing()
      return
    }
    if key.isEmpty && ["title", "creator", "p", "h1", "h2", "h3"].contains(e) {
      key = e
      text = ""
      at = depth
    }
    switch e {
    case "rootfile": if opf.isEmpty { opf = a["full-path"] ?? "" }
    case "meta": if a["name"] == "cover" { legacy = a["content"] ?? "" }
    case "item":
      if let id = a["id"], let src = a["href"] {
        href[id] = src
        if a["properties"]?.split(separator: " ").contains("cover-image") == true { cover = src }
      }
    case "itemref": if let id = a["idref"] { spine.append(id) }
    case "img", "image":
      if let src = a["src"] ?? a["href"] ?? a["xlink:href"] { images.append(src) }
    default: break
    }
  }
  func parser(_ parser: XMLParser, foundCharacters s: String) {
    if !key.isEmpty && text.utf8.count < 1000 { text += s }
  }
  func parser(_ parser: XMLParser, foundCDATA block: Data) {
    if let s = String(data: block, encoding: .utf8) { self.parser(parser, foundCharacters: s) }
  }
  func parser(
    _ parser: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?
  ) {
    defer { depth -= 1 }
    guard at == depth && !key.isEmpty else { return }
    let v = tidy(text)
    switch key {
    case "title": if title.isEmpty { title = v }
    case "creator": if author.isEmpty { author = v }
    default: if !v.isEmpty && lines.count < 18 { lines.append(v) }
    }
    key = ""
    text = ""
  }
}
func smallJPG(_ data: Data) -> Data? {
  let opts: [CFString: Any] = [
    kCGImageSourceThumbnailMaxPixelSize: 560, kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
  ]
  guard let source = CGImageSourceCreateWithData(data as CFData, nil),
    let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
  else { return nil }
  return NSBitmapImageRep(cgImage: thumb).representation(
    using: .jpeg, properties: [.compressionFactor: 0.90])
}
func member(_ base: String, _ path: String) -> String {
  let s = String(path.prefix(while: { $0 != "#" }))
  var parts = base.split(separator: "/").dropLast().map(String.init)
  for piece in (s.removingPercentEncoding ?? s).split(separator: "/") {
    if piece == ".." {
      if parts.isEmpty { return "" }
      parts.removeLast()
    } else if piece != "." {
      parts.append(String(piece))
    }
  }
  return parts.joined(separator: "/")
}
struct BookInfo: Codable, Equatable {
  var title: String
  var author: String = ""
  var edition: String = ""
  var subtitle: String = ""
  var cover: Data?
}
func titlePage(_ rows: [String], backup: String) -> BookInfo {
  let clean = rows.map(tidy).filter {
    !["扉页", "目录", "目錄", "正文", "封面", "版权信息", "书名页", "Title Page", "Contents"].contains($0)
  }
  var name = tidy(backup)
  var sub = ""
  let first = clean.first ?? ""
  if !first.isEmpty, first.count <= 86,
    first.range(
      of: "^(第[一二三四五六七八九十0-9]+[卷章节回]|序言|前言|Chapter |[0-9]+[ .、])|[。！？]$",
      options: .regularExpression) == nil
  {
    name = first.replacingOccurrences(of: "^(书名|書名)[:：] *", with: "", options: .regularExpression)
  }
  if name.contains("——") {
    let sides = name.components(separatedBy: "——")
    if !(sides.first ?? "").isEmpty {
      name = sides[0]
      sub = sides.dropFirst().joined(separator: "——")
    }
  }
  let a =
    clean.first {
      $0.count <= 100
        && $0.range(of: "^(作者|著者|Author|By|by)[：: ]", options: .regularExpression) != nil
    } ?? ""
  let author = a.replacingOccurrences(
    of: "^(作者|著者|Author|By|by)[：: ]+ *", with: "", options: .regularExpression)
  return BookInfo(title: name.isEmpty ? "未命名书籍" : name, author: author, subtitle: sub)
}
func bookInfo(_ url: URL) throws -> BookInfo {
  let z = try Archive(url)
  guard let path = BookXML(z.read("META-INF/container.xml"))?.opf,
    let package = BookXML(z.read(path)), !package.spine.isEmpty
  else {
    throw Failure(tr("无法读取 EPUB 书目，请检查文件。", "Could not read the EPUB metadata. Check the file."))
  }
  let file = url.deletingPathExtension().lastPathComponent
  let neutral =
    file.range(
      of: "^(?:三色版|章节版|舒读版|护眼版|夜读版|青纸版|日夜版|阅读|论文精读|电子书)-[0-9a-fA-F]{8,12}$",
      options: .regularExpression) != nil
  var edition = neutral ? String(file.prefix(while: { $0 != "-" })) : ""
  if edition.isEmpty, let last = file.split(separator: "-").last, last.count <= 6,
    last.hasSuffix("版") || last.hasSuffix("精读") || last == "青纸"
  {
    edition = String(last)
  }
  let codeTitle =
    package.title.range(
      of: "^(?:三色版|章节版|舒读版|护眼版|夜读版|青纸版|日夜版|阅读|论文精读|电子书)(?:[ ·-]+[a-fA-F0-9]{8,12})?$",
      options: .regularExpression) != nil
  let versioned = !edition.isEmpty && package.title.contains(" · ")
  let needTitle = package.title.isEmpty || codeTitle || versioned
  let fallback = neutral ? "未命名书籍" : file
  var info = BookInfo(
    title: needTitle ? fallback : package.title, author: package.author, edition: edition)
  let art = package.cover.isEmpty ? (package.href[package.legacy] ?? "") : package.cover
  if !art.isEmpty, let bytes = z.read(member(path, art), limit: 16_000_000) {
    info.cover = smallJPG(bytes)
  }
  for (i, id) in package.spine.prefix(3).enumerated() {
    if !needTitle && info.cover != nil { break }
    guard let link = package.href[id] else { continue }
    let k = member(path, link)
    guard let page = BookXML(z.read(k)) else { continue }
    if info.cover == nil && (i == 0 || link.lowercased().contains("cover")), page.lines.count < 3,
      let src = page.images.first,
      let dat = z.read(member(k, src), limit: 16_000_000)
    {
      info.cover = smallJPG(dat)
    }
    if needTitle && info.title == fallback && !page.lines.isEmpty {
      let front = titlePage(page.lines, backup: fallback)
      info.title = front.title
      info.subtitle = front.subtitle
      if info.author.isEmpty { info.author = front.author }
    }
  }
  return info
}
struct LibraryBook: Identifiable {
  let url: URL
  let modified: Date
  let stamp: String
  var info: BookInfo
  var id: String { url.lastPathComponent }
  var generated: Bool {
    url.lastPathComponent.range(of: "^(?:舒读版|三色版)-[0-9a-fA-F]{8,12}[.]epub$", options: .regularExpression)
      != nil
  }
  var key: String {
    info.title.lowercased().filter { !$0.isWhitespace } + "|"
      + info.author.lowercased().filter { !$0.isWhitespace }
  }
  var caption: String {
    generated ? tr("舒读版", "Paper") : (info.edition.isEmpty ? "EPUB" : info.edition)
  }
}
func bookStamp(_ url: URL) -> String {
  let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
  let raw =
    url.lastPathComponent + "|" + String(v?.fileSize ?? 0) + "|"
    + String(v?.contentModificationDate?.timeIntervalSince1970 ?? 0)
  return SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
}
func recordURL(_ key: String) throws -> URL {
  var dir = try localFolder().deletingLastPathComponent().appendingPathComponent(
    "Covers.noindex", isDirectory: true)
  let fs = FileManager.default
  guard dir.resolvingSymlinksInPath().path == dir.path else {
    throw Failure(tr("书目信息目录不可用。", "Metadata folder unavailable."))
  }
  if !fs.fileExists(atPath: dir.path) {
    try fs.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    var rv = URLResourceValues()
    rv.isExcludedFromBackup = true
    try dir.setResourceValues(rv)
  }
  return dir.appendingPathComponent(key + ".json")
}
func remember(_ info: BookInfo, for f: URL) throws {
  let path = try recordURL(bookStamp(f))
  try JSONEncoder().encode(info).write(to: path, options: .atomic)
  try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
}
func readCard(_ f: URL) -> LibraryBook {
  let stamp = bookStamp(f)
  let date =
    (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
    ?? .distantPast
  let saved = (try? recordURL(stamp)).flatMap { try? Data(contentsOf: $0) }.flatMap {
    try? JSONDecoder().decode(BookInfo.self, from: $0)
  }
  let info =
    saved ?? (try? bookInfo(f)) ?? BookInfo(title: f.deletingPathExtension().lastPathComponent)
  return LibraryBook(url: f, modified: date, stamp: stamp, info: info)
}
func infoFromOriginal(_ src: URL, _ pdf: PDFDocument?, _ book: Manuscript) -> BookInfo {
  let base = src.deletingPathExtension().lastPathComponent
  let guess = titlePage(book.parts.prefix(10).map { $0.text }, backup: base)
  var title =
    base == "Sample" && src == Bundle.main.url(forResource: "Sample", withExtension: "pdf")
    ? "山里的邮局" : base
  if base.range(
    of: "^(?:[0-9a-fA-F_-]{8,}|[0-9]+|未命名.*|扫描件.*|Untitled.*)$", options: .regularExpression) != nil
  {
    title = guess.title
  }
  let meta = pdf?.documentAttributes
  if let given = meta?[PDFDocumentAttribute.titleAttribute] as? String, !given.isEmpty,
    given.count < 125, !given.lowercased().hasPrefix("untitled"), given != "untitled"
  {
    title = tidy(given)
  }
  var info = BookInfo(
    title: title,
    author: tidy(meta?[PDFDocumentAttribute.authorAttribute] as? String ?? guess.author))
  if let page = pdf?.page(at: 0),
    page.bounds(for: .cropBox).height > page.bounds(for: .cropBox).width,
    (page.string ?? "").count < 220,
    let im = try? raster(page, length: 520)
  {
    info.cover = NSBitmapImageRep(cgImage: im).representation(
      using: .jpeg, properties: [.compressionFactor: 0.87])
  }
  return info
}

extension Model {
  func refresh() {
    guard let folder = try? localFolder() else { return }
    let old = Dictionary(uniqueKeysWithValues: catalog.map { ($0.stamp, $0) })
    scanID += 1
    let token = scanID
    scanning = true
    shelfQueue.async {
      do {
        let keys: Set<URLResourceKey> = [
          .isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey,
        ]
        let urls = try FileManager.default.contentsOfDirectory(
          at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        var found = [LibraryBook]()
        for url in urls where url.pathExtension.lowercased() == "epub" {
          guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true,
            v.isSymbolicLink == false
          else { continue }
          found.append(autoreleasepool { old[bookStamp(url)] ?? readCard(url) })
        }
        let books = found.sorted {
          $0.modified == $1.modified ? $0.id < $1.id : $0.modified > $1.modified
        }
        DispatchQueue.main.async {
          guard self.scanID == token else { return }
          self.catalog = books
          self.saved = books.map { $0.url }
          self.scanning = false
          if let want = self.preferID, books.contains(where: { $0.id == want }) {
            self.focusID = want
            self.preferID = nil
          } else if !books.contains(where: { $0.id == self.focusID }) {
            self.focusID = books.first?.id ?? ""
          }
        }
      } catch {
        DispatchQueue.main.async {
          if self.scanID == token {
            self.scanning = false
            self.notice = tr("暂时无法读取本地书架。", "Could not read the local shelf.")
          }
        }
      }
    }
  }
  func updateCard(_ book: LibraryBook, info: BookInfo) throws {
    guard accepts(book.url), bookStamp(book.url) == book.stamp,
      let i = catalog.firstIndex(where: { $0.url == book.url })
    else { throw Failure(tr("文件已移动，请刷新书架。", "File moved. Refresh your shelf.")) }
    var clean = info
    clean.title = tidy(info.title)
    clean.author = tidy(info.author)
    clean.edition = tidy(info.edition)
    guard !clean.title.isEmpty else { throw Failure(tr("请填写书名。", "Enter a title.")) }
    try remember(clean, for: book.url)
    catalog[i].info = clean
    focusID = book.id
    refresh()
  }
  func goHome() {
    search = ""
    shelf = true
    if let f = result { preferID = f.lastPathComponent }
    refresh()
  }
  func importBook(_ f: URL) {
    guard !working && !importing && !sending else {
      busyAlert()
      return
    }
    guard f.isFileURL else {
      notice = tr("请选择本地文件。", "Select a local file.")
      return
    }
    let ext = f.pathExtension.lowercased()
    if ["pdf", "txt"].contains(ext) {
      load(f)
      return
    }
    guard ext == "epub" else {
      notice = tr("支持 EPUB、PDF 和 UTF-8 TXT。", "Choose an EPUB, PDF or UTF-8 TXT.")
      return
    }
    if accepts(f) {
      shelf = true
      preferID = f.lastPathComponent
      search = ""
      refresh()
      report(tr("书架已有这本书，已选中。", "Already on your shelf. Book selected."))
      return
    }
    let access = f.startAccessingSecurityScopedResource()
    do { fromCloud = try isDownloaded(f) } catch {
      if access { f.stopAccessingSecurityScopedResource() }
      failImport(error.localizedDescription)
      return
    }
    shelf = true
    stageTitle = tr("正在导入 EPUB", "Importing EPUB")
    activityName = f.lastPathComponent
    message = tr("读取书名和封面", "Reading title and cover")
    toast = ""
    let existing = saved
    importing = true
    shelfQueue.async {
      defer { if access { f.stopAccessingSecurityScopedResource() } }
      do {
        var info = try bookInfo(f)
        let folder = try localFolder()
        let tmp = folder.appendingPathComponent("." + UUID().uuidString + ".part")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let id = "典藏-" + UUID().uuidString.prefix(10)
        let url = folder.appendingPathComponent(id + ".epub")
        let fs = FileManager.default
        let n = try f.resourceValues(forKeys: [.fileSizeKey]).fileSize
        if let old = existing.first(where: {
          (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) == n
            && fs.contentsEqual(atPath: $0.path, andPath: f.path)
        }) {
          DispatchQueue.main.async {
            self.importing = false
            self.stageTitle = ""
            self.search = ""
            self.preferID = old.lastPathComponent
            self.refresh()
            self.report(tr("书架已有这本书，已选中。", "Already on your shelf. Book selected."))
          }
          return
        }
        let bytes = try Data(contentsOf: f, options: .mappedIfSafe)
        try bytes.write(to: tmp, options: .withoutOverwriting)
        try fs.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tmp.path)
        try fs.moveItem(at: tmp, to: url)
        if info.title.isEmpty { info.title = f.deletingPathExtension().lastPathComponent }
        let importedTitle = info.title
        let warning: Bool
        do {
          try remember(info, for: url)
          warning = false
        } catch { warning = true }
        DispatchQueue.main.async {
          self.importing = false
          self.stageTitle = ""
          self.preferID = url.lastPathComponent
          self.search = ""
          self.refresh()
          self.report(tr("已导入《", "Imported “") + importedTitle + tr("》", "”"))
          if warning {
            self.notice = tr("电子书已导入，但本机书目信息未保存。", "File imported, but metadata was not saved.")
          }
        }
      } catch { DispatchQueue.main.async { self.failImport(error.localizedDescription) } }
    }
  }
  func pickBook() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf, .plainText, UTType(filenameExtension: "epub")!]
    panel.message = tr(
      "EPUB 直接加入书架，PDF 和 TXT 先排版再保存。",
      "EPUB goes straight to the shelf. Preview PDF and TXT before saving.")
    panel.prompt = tr("导入书籍", "Import")
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    if panel.runModal() == .OK, let url = panel.url { importBook(url) }
  }
  func direct(_ book: LibraryBook, air: Bool) {
    guard accepts(book.url), bookStamp(book.url) == book.stamp else {
      notice = tr("书籍已更改，请刷新后重新选择。", "File changed. Refresh and select the book again.")
      refresh()
      return
    }
    focusID = book.id
    prepareDelivery(book.url, air: air, info: book.info)
  }
}
