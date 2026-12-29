import AppKit
import Foundation
import PDFKit
import zlib

// Store uncompressed ZIP entries so the first mimetype record has no extra fields.
extension Data {
  fileprivate mutating func le<T: FixedWidthInteger>(_ n: T) {
    var x = n.littleEndian
    Swift.withUnsafeBytes(of: &x) { self.append(contentsOf: $0) }
  }
}
struct EpubContainer {
  var bytes = Data(), toc = Data(), count: UInt16 = 0
  mutating func add(_ name: String, _ content: String) throws {
    try add(name, Data(content.utf8))
  }
  mutating func add(_ name: String, _ data: Data) throws {
    let file = Data(name.utf8)
    guard count < 65534, bytes.count + data.count < 1_000_000_000 else {
      throw Failure(tr("书稿过大，请分卷导出。", "Book too large. Export smaller volumes."))
    }
    let offset = UInt32(bytes.count)
    let crc = data.withUnsafeBytes { buf in
      UInt32(crc32(0, buf.bindMemory(to: UInt8.self).baseAddress, UInt32(buf.count)))
    }
    var a = Data()
    for n: UInt16 in [20, 0, 0, 0, 33] { a.le(n) }
    a.le(crc)
    a.le(UInt32(data.count))
    a.le(UInt32(data.count))
    a.le(UInt16(file.count))
    a.le(UInt16(0))
    bytes.le(UInt32(0x0403_4b50))
    bytes.append(a)
    bytes.append(file)
    bytes.append(data)
    toc.le(UInt32(0x0201_4b50))
    toc.le(UInt16(20))
    toc.append(a)
    toc.append(Data(repeating: 0, count: 10))
    toc.le(offset)
    toc.append(file)
    count += 1
  }
  mutating func close() -> Data {
    let start = UInt32(bytes.count)
    bytes.append(toc)
    bytes.le(UInt32(0x0605_4b50))
    bytes.le(UInt32(0))
    bytes.le(count)
    bytes.le(count)
    bytes.le(UInt32(toc.count))
    bytes.le(start)
    bytes.le(UInt16(0))
    return bytes
  }
}
func xml(_ s: String) -> String {
  String(
    s.unicodeScalars.filter {
      $0.value >= 32 && $0.value != 65534 && $0.value != 65535 || [9, 10, 13].contains($0.value)
    }
  )
  .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
  .replacingOccurrences(of: ">", with: "&gt;")
}
// The reader handles pagination, bookmarks and reading position. Only a color key is stored.
// In non-scripted EPUB readers the controls stay hidden and native themes remain available.
let paperControls = #"""
  <div class="zy-controls" role="group" aria-label="阅读配色">
  <button type="button" data-paper="paper" aria-pressed="true" title="舒读，跟随图书外观"><span aria-hidden="true"></span>舒读</button>
  <button type="button" data-paper="tea" aria-pressed="false"><span aria-hidden="true"></span>护眼</button>
  <button type="button" data-paper="night" aria-pressed="false"><span aria-hidden="true"></span>夜读</button>
  </div>
  """#
let paperStyles = #"""
  .zy-controls {display:none; text-align:center; margin:.45em 0 1.2em; line-height:1.4; break-inside:avoid; page-break-inside:avoid; break-after:avoid; page-break-after:avoid; font-family:"PingFang SC",sans-serif}
  html.zy-ready .zy-controls {display:block}
  .zy-controls button {font:inherit; font-size:.84em; border:1px solid transparent; color:inherit; background:transparent; border-radius:1.4em; padding:.55em .64em; margin:.15em .08em; min-height:2.7em; -webkit-appearance:none; appearance:none; cursor:pointer; touch-action:manipulation; -webkit-user-select:none; user-select:none}
  .zy-controls button[aria-pressed="true"] {border-color:currentColor}
  .zy-controls span {display:inline-block; width:.75em; height:.75em; border-radius:50%; vertical-align:baseline; margin-right:.36em; box-shadow:inset 0 0 0 1px rgba(128,128,128,.52); background-color:#f7efe3}
  .zy-controls button[data-paper="tea"] span {background-color:#acd5b1}
  .zy-controls button[data-paper="night"] span {background-color:#33363b}
  html[data-zy="tea"] {--zy-bg:#DDEFDB;--zy-text:#22372C}
  html[data-zy="night"] {--zy-bg:#1A1C1D;--zy-text:#DAD6D3}
  html[data-zy="tea"],html[data-zy="night"],html[data-zy] body,html[data-zy] body>section,html[data-zy] .opener {background-color:var(--zy-bg) !important}
  html[data-zy],html[data-zy] body,html[data-zy] body * {color:var(--zy-text) !important; -webkit-text-fill-color:var(--zy-text) !important}
  @media (prefers-color-scheme:dark) {
      html[data-zy="tea"] {--zy-bg:#192620;--zy-text:#D8E7DB}
  }
  """#
func paperScript(_ uid: String) -> String {
  let bookKey = uid.filter { $0.isHexDigit }
  return #"""
    (function(){
      'use strict';
      var key="zheye.palette.\#(bookKey)",root=document.documentElement,choice="paper";
      function valid(x){return x==="tea"||x==="night"||x==="paper";}
      function restore(){
        try {var v=window.localStorage.getItem(key);if(valid(v)) choice=v;}catch(e){}
        paint();
      }
      function paint(){
        if(choice==="paper")root.removeAttribute("data-zy");else root.setAttribute("data-zy",choice);
        var bars=document.querySelectorAll(".zy-controls button");
        for(var i=0;i<bars.length;i++){
          var button=bars[i];
          button.setAttribute("aria-pressed",button.getAttribute("data-paper")===choice?"true":"false");
        }
      }
      function set(button){
        var value=button.getAttribute("data-paper");
        if(!valid(value))return;
        choice=value;
        try{window.localStorage.setItem(key,value);}catch(e){}
        paint();
      }
      function bind(){
        var buttons=document.querySelectorAll(".zy-controls button");
        for(var i=0;i<buttons.length;i++){
          (function(btn){
            var pos=null;
            btn.addEventListener("touchstart",function(e){
              pos=e.touches.length===1?[e.touches[0].clientX,e.touches[0].clientY]:null;
            },{passive:true});
            btn.addEventListener("touchcancel",function(){pos=null;});
            btn.addEventListener("touchend",function(e){
              var t=e.changedTouches[0],p=pos;pos=null;
              if(!p||!t||Math.abs(t.clientX-p[0])>10||Math.abs(t.clientY-p[1])>10)return;
              e.preventDefault();e.stopPropagation();set(btn);
            },{passive:false});
            btn.addEventListener("click",function(e){e.preventDefault();e.stopPropagation();set(btn);});
          })(buttons[i]);
        }
        restore();
        root.classList.add("zy-ready");
      }
      if(document.readyState==="loading")document.addEventListener("DOMContentLoaded",bind);else bind();
      window.addEventListener("storage",function(e){if(e.key===key&&valid(e.newValue)){choice=e.newValue;paint();}});
      window.addEventListener("pageshow",restore);
      window.addEventListener("focus",restore);
      document.addEventListener("visibilitychange",function(){if(!document.hidden)restore();});
    })();
    """#
}
func interactiveChapter(_ xhtml: String, english: Bool) -> String {
  let controls =
    english
    ? paperControls
      .replacingOccurrences(of: "阅读配色", with: "Reading palette")
      .replacingOccurrences(of: "舒读，跟随图书外观", with: "Follow the reader theme")
      .replacingOccurrences(of: "舒读", with: "Paper")
      .replacingOccurrences(of: "护眼", with: "Sage")
      .replacingOccurrences(of: "夜读", with: "Night") : paperControls
  let script = #"<script type="text/javascript" src="paper.js"></script>"#
  return xhtml.replacingOccurrences(of: "</head>", with: script + "</head>")
    .replacingOccurrences(of: "</h1>", with: "</h1>" + controls)
    .replacingOccurrences(of: "</h2>", with: "</h2>" + controls)
    .replacingOccurrences(
      of: "<p class=\"back\"><a href=\"#top\"",
      with: controls + "<p class=\"back\"><a href=\"#top\"")
}
func makeEPUB(
  _ book: Manuscript, title: String, look: Look, to file: URL, source: PDFDocument? = nil,
  progress: (Int) throws -> Void
) throws {
  let sample = book.parts.prefix(60).map { $0.text }.joined().prefix(3000)
  let latin = sample.filter { $0.isASCII && $0.isLetter }.count
  let english = latin > 30 && latin > sample.filter { !$0.isASCII && $0.isLetter }.count * 3
  let lang = english ? "en" : "zh-Hans"
  let contents = english ? "Contents" : "目录"
  let mainTitle = english ? "Text" : "正文"
  let head = "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
  func doc(_ name: String, _ body: String) -> String {
    head
      + "<html xmlns=\"http://www.w3.org/1999/xhtml\" xmlns:epub=\"http://www.idpf.org/2007/ops\" xml:lang=\"\(lang)\" lang=\"\(lang)\"><head><title>\(xml(name))</title><link rel=\"stylesheet\" type=\"text/css\" href=\"style.css\"/></head><body>\(body)</body></html>"
  }
  var z = EpubContainer()
  try z.add("mimetype", "application/epub+zip")
  try z.add(
    "META-INF/container.xml",
    head
      + "<container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"OPS/package.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>"
  )
  let font = look.serif ? "'Songti SC', serif" : "'PingFang SC', sans-serif"
  // Navigation and chapter structure are independent of the selected palette.
  let css = """
    body{font-family:\(font);line-height:\(look.pitch);margin:0 \(max(0,(look.margin-28)/3.93))%;line-break:strict}
    p{font-family:\(font);font-weight:400;font-size:\(look.size/16.0)em;line-height:\(look.pitch);letter-spacing:.018em;text-indent:0;margin:0 0 .95em;text-align:justify;orphans:2;widows:2}
    h1,h2{font-weight:500;line-height:1.5;text-align:left;page-break-after:avoid}
    h1{font-size:1.38em;margin:1.65em 0 1.45em}
    h2{font-size:\(look.size/16.0 * 1.06)em;margin:1.45em 0 .92em}
    .opener + h2{margin-top:.35em}
    ol{margin:0;padding:0;list-style:none}
    li{margin:.75em 0;line-height:1.5;page-break-inside:avoid}
    li ol{font-size:.93em;padding-left:1.2em}
    a{color:inherit;text-decoration:none}
    .back{font-size:.82em;text-indent:0;opacity:.78;line-height:1.55;margin:2em 0}
    .scan{margin:1em 0;page-break-inside:avoid;text-align:center}
    .scan img{max-width:100%;max-height:88vh;height:auto}
    .back a{text-decoration:underline}
    .opener{page-break-after:always;break-after:page}
    .opener h1{margin-top:1em}
    .opener li{margin:.64em 0}
    """
  try z.add("OPS/style.css", css + "\n" + paperStyles)
  let uid = UUID().uuidString
  try z.add("OPS/paper.js", paperScript(uid))
  struct Chapter {
    var title: String
    var paragraphs: [String] = []
    var anchor: [Int: Int] = [:]
    var pictures: [Int: Int] = [:]
    var length = 0
    var isContents: Bool {
      ["目录", "目錄", "Contents", "TableofContents"].contains(title.filter { !$0.isWhitespace })
    }
  }
  var part = [Chapter]()
  for (i, p) in book.parts.enumerated() {
    try progress(i)
    if p.heading {
      part.append(Chapter(title: p.text))
      continue
    }
    if part.isEmpty { part.append(Chapter(title: mainTitle)) }
    if part[part.count - 1].length > 240000 {
      part.append(Chapter(title: english ? "Part \(part.count+1)" : "续读 · \(part.count+1)"))
    }
    let k = part.count - 1
    if let num = p.image { part[k].pictures[part[k].paragraphs.count] = num }
    part[k].paragraphs.append(p.text)
    part[k].length += p.text.utf8.count
  }
  guard !part.isEmpty else { throw Failure(tr("没有可导出的文字。", "No text to export.")) }
  // Treat a parenthesized number as a section only in a consecutive series.
  let sectionPattern = try NSRegularExpression(
    pattern: "^(?:[（(]([0-9０-９]{1,3})[）)]|第[零〇一二三四五六七八九十百0-9０-９]+节)")
  for k in part.indices where !part[k].isContents {
    var positions = [Int]()
    var hasExplicit = false
    for (j, s) in part[k].paragraphs.enumerated() where s.count < 50 {
      let r = NSRange(s.startIndex..., in: s)
      guard let m = sectionPattern.firstMatch(in: s, range: r) else { continue }
      if m.range(at: 1).location != NSNotFound {
        let n = (s as NSString).substring(with: m.range(at: 1))
          .precomposedStringWithCompatibilityMapping
        if Int(n) != positions.count + 1 { continue }
      } else {
        hasExplicit = true
      }
      positions.append(j)
    }
    if positions.count >= 2 || hasExplicit {
      for (i, j) in positions.enumerated() { part[k].anchor[j] = i + 1 }
    }
  }
  func key(_ text: String) -> String {
    text.replacingOccurrences(
      of: "^(第[一二三四五六七八九十百千零〇0-9]+[章节節]|[0-9]+、|[（(][0-9]+[）)])", with: "",
      options: .regularExpression
    )
    .filter { $0.isLetter || $0.isNumber }
  }
  let printed = part.firstIndex(where: { $0.isContents })
  var labels = [String: String]()
  if let i = printed {
    for s in part[i].paragraphs where s.count < 65 {
      let k = key(s)
      if !k.isEmpty { labels[k] = s }
    }
  }
  func label(_ title: String) -> String { labels[key(title)] ?? title }
  func href(_ i: Int) -> String { "c\(i+1).xhtml" }
  func link(_ target: String, _ caption: String) -> String {
    "<a href=\"\(target)\">\(xml(caption))</a>"
  }
  var targets = [(String, String)]()
  for i in part.indices where !part[i].isContents {
    targets.append((key(part[i].title), href(i) + "#top"))
    for j in part[i].anchor.keys.sorted() {
      targets.append((key(part[i].paragraphs[j]), href(i) + "#s\(part[i].anchor[j]!)"))
    }
  }
  // Only replace the printed list if every line has an unambiguous forward destination.
  var matched = [Int: String]()
  var start = 0
  if let i = printed {
    for (j, text) in part[i].paragraphs.enumerated()
    where text.count < 65 && part[i].pictures[j] == nil {
      let k = key(text)
      if !k.isEmpty, let hit = targets.indices.dropFirst(start).first(where: { targets[$0].0 == k })
      {
        matched[j] = targets[hit].1
        start = hit + 1
      }
    }
  }
  let hasCompleteList =
    printed.map { !matched.isEmpty && matched.count == part[$0].paragraphs.count } ?? false
  let indexFile = printed.map(href) ?? "nav.xhtml"
  let bodyStart =
    part.indices.first { i in
      !part[i].isContents
        && (!part[i].anchor.isEmpty
          || part[i].title.range(of: "^(第.+[章回卷部]|[0-9]+、|Chapter )", options: .regularExpression)
            != nil)
    } ?? part.indices.first(where: { !part[$0].isContents }) ?? 0
  var ncx = ""
  var items = ""
  var spine = ""
  var links = ""
  var order = 0
  var hasSubs = false
  var chapterList = ""
  for i in part.indices where !part[i].isContents && part[i].title != "扉页" {
    chapterList += "<li>" + link(href(i) + "#top", label(part[i].title)) + "</li>"
  }
  for i in part.indices {
    let c = part[i]
    let name = href(i)
    let id = "c\(i+1)"
    let caption = label(c.title)
    let base = name + "#top"
    order += 1
    links += "<li>" + link(base, caption)
    ncx +=
      "<navPoint id=\"\(id)\" playOrder=\"\(order)\"><navLabel><text>\(xml(caption))</text></navLabel><content src=\"\(base)\"/>"
    var subs = ""
    for j in c.anchor.keys.sorted() {
      let sub = "s\(c.anchor[j]!)"
      let dest = name + "#" + sub
      let title = label(c.paragraphs[j])
      subs += "<li>" + link(dest, title) + "</li>"
      order += 1
      ncx +=
        "<navPoint id=\"\(id)-\(sub)\" playOrder=\"\(order)\"><navLabel><text>\(xml(title))</text></navLabel><content src=\"\(dest)\"/></navPoint>"
    }
    if !subs.isEmpty {
      hasSubs = true
      links += "<ol>" + subs + "</ol>"
    }
    links += "</li>"
    ncx += "</navPoint>"
    var body = "<h1 id=\"top\">\(xml(caption))</h1>"
    if c.isContents && hasCompleteList && i == printed {
      body += "<ol>\(chapterList)</ol>"
    } else {
      if !subs.isEmpty {
        body =
          "<div class=\"opener\">" + body + "<ol>" + subs + "</ol><p class=\"back\">"
          + link(indexFile, english ? "Contents" : "返回总目录") + "</p></div>"
      }
      for (j, line) in c.paragraphs.enumerated() {
        if let num = c.pictures[j] {
          try progress(book.parts.count)
          let item = "image-\(i)-\(j)"
          let resource = item + ".jpg"
          try autoreleasepool {
            guard let page = source?.page(at: num) else {
              throw Failure(
                tr(
                  "无法读取原书第 \(num+1) 页，请重新导入。",
                  "Could not read source page \(num+1). Import the file again."))
            }
            let img = try raster(page, length: 2000)
            let bitmap = NSBitmapImageRep(cgImage: img)
            guard
              let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.86])
            else {
              throw Failure(
                tr("原页图像无法写入，请重新导入。", "Could not embed the page. Import the file again."))
            }
            try z.add("OPS/" + resource, jpeg)
          }
          items += "<item id=\"\(item)\" href=\"\(resource)\" media-type=\"image/jpeg\"/>"
          body +=
            "<div class=\"scan\"><img src=\"\(resource)\" alt=\"\(english ? "Source page" : "原页") \(num+1)\"/></div>"
        } else if let n = c.anchor[j] {
          body += "<h2 id=\"s\(n)\">\(xml(line))</h2>"
        } else if i == printed, let path = matched[j] {
          body += "<p>" + link(path, line) + "</p>"
        } else {
          for t in readingGroups(line, look.easy) { body += "<p>\(xml(t))</p>" }
        }
      }
    }
    if !c.isContents {
      let local = subs.isEmpty ? "" : link("#top", english ? "Chapter" : "本章目录") + "　　 "
      body += "<p class=\"back\">" + local + link(indexFile, english ? "Contents" : "全书目录") + "</p>"
    }
    let semantics =
      c.isContents ? "frontmatter" : (i < bodyStart ? "frontmatter" : "bodymatter chapter")
    try z.add(
      "OPS/" + name,
      interactiveChapter(
        doc(caption, "<section epub:type=\"\(semantics)\">" + body + "</section>"), english: english
      ))
    items +=
      "<item id=\"\(id)\" href=\"\(name)\" media-type=\"application/xhtml+xml\" properties=\"scripted\"/>"
    spine += "<itemref idref=\"\(id)\"/>"
  }
  if printed == nil { spine = "<itemref idref=\"nav\"/>" + spine }
  let marks =
    "<nav epub:type=\"landmarks\" hidden=\"hidden\"><h2>\(contents)</h2><ol><li><a epub:type=\"toc\" href=\"\(indexFile)\">\(contents)</a></li><li><a epub:type=\"bodymatter\" href=\"\(href(bodyStart))#top\">\(mainTitle)</a></li></ol></nav>"
  try z.add(
    "OPS/nav.xhtml",
    doc(
      contents,
      "<nav id=\"toc\" epub:type=\"toc\" role=\"doc-toc\"><h1>\(contents)</h1><ol>\(links)</ol></nav>"
        + marks))
  let time = ISO8601DateFormatter().string(from: Date())
  let legacy = """
    <ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head><meta name="dtb:uid" content="urn:uuid:\(uid)"/><meta name="dtb:depth" content="\(hasSubs ? 2:1)"/><meta name="dtb:totalPageCount" content="0"/><meta name="dtb:maxPageNumber" content="0"/></head><docTitle><text>\(xml(title))</text></docTitle><navMap>\(ncx)</navMap></ncx>
    """
  try z.add("OPS/toc.ncx", head + legacy)
  let opf = """
    <package prefix="ibooks: http://vocabulary.itunes.apple.com/rdf/ibooks/vocabulary-extensions-1.0/" xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid" xml:lang="\(lang)"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:identifier id="uid">urn:uuid:\(uid)</dc:identifier><dc:title>\(xml(title))</dc:title><dc:language>\(lang)</dc:language><meta property="dcterms:modified">\(time)</meta><meta property="ibooks:specified-fonts">true</meta></metadata><manifest><item id="palette" href="paper.js" media-type="application/javascript"/><item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/><item id="nav" href="nav.xhtml" properties="nav" media-type="application/xhtml+xml"/><item id="css" href="style.css" media-type="text/css"/>\(items)</manifest><spine toc="ncx">\(spine)</spine></package>
    """
  try z.add("OPS/package.opf", head + opf)
  try z.close().write(to: file, options: .withoutOverwriting)
}
func readTXT(_ url: URL) throws -> Manuscript {
  guard let s = try? String(contentsOf: url, encoding: .utf8) else {
    throw Failure(tr("请先将 TXT 保存为 UTF-8 编码。", "Save the TXT file as UTF-8."))
  }
  var b = Manuscript()
  var numeric = 1
  var inTOC = false
  var tocLines = 0
  for row in s.split(whereSeparator: { $0.isNewline }) {
    let text = row.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { continue }
    let compact = text.count < 44 ? text.filter { !$0.isWhitespace } : ""
    let numericHeader = text.hasPrefix("\(numeric)、") && text.count < 34
    let naturalHeader =
      text.count < 44
      && text.range(
        of: "^(第[0-9一二三四五六七八九十百零〇两]+[章卷回部]|Chapter\\s+\\d+\\b)",
        options: [.regularExpression, .caseInsensitive]) != nil
    let preface = [
      "Preface", "Foreword", "Introduction", "Afterword", "Acknowledgments", "序", "前言", "序言", "引言",
      "后记", "尾声", "序章", "附录", "致谢",
    ].contains(compact)
    let toc = ["目录", "目錄", "Contents", "TableofContents"].contains(compact)
    if inTOC
      && (text.count > 58 || (preface && tocLines > 2) || (numericHeader && tocLines > 2)
        || (naturalHeader && tocLines > 2 && b.parts.contains(where: { $0.text == text })))
    {
      inTOC = false
    }
    let heading = toc || (!inTOC && (preface || numericHeader || naturalHeader))
    if numericHeader && heading { numeric += 1 }
    if toc {
      inTOC = true
      tocLines = 0
    }
    if inTOC { tocLines += 1 }
    b.parts.append(Para(text: text, heading: heading))
  }
  guard !b.parts.isEmpty else { throw Failure(tr("TXT 中没有正文。", "The TXT file is empty.")) }
  return b
}
