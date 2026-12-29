import AppKit
import Foundation
import PDFKit

// Exercises the converter in a temporary folder. No library, reader or AirDrop service is opened.
@main struct Smoke {
  static func main() throws {
    let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let sample = URL(fileURLWithPath: "Resources/Sample.pdf")
    guard let doc = PDFDocument(url: sample) else { throw Failure("Missing sample") }
    let mixed = try parse(doc, force: false) { _, _, _ in }
    precondition(mixed.total == 4 && mixed.scans == 2)
    let preview = try paginate(mixed, Look())
    precondition(!preview.isEmpty)
    print("PDF: 4 pages, 2 OCR attempts, \(mixed.images) preserved as images")
    let text = String(repeating: "渡船到岸的时候，雨刚好停了。", count: 32)
    let groups = readingGroups(text, true)
    precondition(groups.count > 1 && groups.joined() == text)
    precondition(readingGroups(text, false) == [text])
    let quoted = "“" + text + "”"
    precondition(readingGroups(quoted, true) == [quoted])
    let controls = #"<div class="zy-controls" role="group"><button>Paper</button></div>"#
    let old = #"<script type="text/javascript" src="paper.js"></script>"#
      + "<h1>A</h1>" + controls + "<h2>B</h2>" + controls + "<p>Text</p>"
    let clean = try LegacyPalette.clean(Data(old.utf8), file: "OPS/c1.xhtml")
    precondition(String(decoding: clean, as: UTF8.self) == "<h1>A</h1><h2>B</h2><p>Text</p>")
    for (name, source) in [
      ("zh", "第一章 渡口\n（1）小路\n" + text + "\n（2）远山\n天晴了。\n第二章 信\n薄薄的一张纸。"),
      (
        "en",
        "Chapter 1 The ferry\nBoth banks of the river lay still. The ferry had returned.\nChapter 2 A letter\nAt last, a reply."
      ),
    ] {
      let input = root.appendingPathComponent(name + ".txt")
      try source.write(to: input, atomically: true, encoding: .utf8)
      let book = try readTXT(input)
      precondition(book.parts.filter { $0.heading }.count == 2)
      let url = root.appendingPathComponent(name + ".epub")
      try makeEPUB(book, title: "A & B", look: Look(), to: url) { _ in }
      let result = try Archive(url)
      let info = try bookInfo(url)
      precondition(info.title == "A & B")
      guard let opf = result.read("OPS/package.opf"), let package = BookXML(opf),
        let nav = result.read("OPS/nav.xhtml"), let css = result.read("OPS/style.css"),
        let chapter = result.read("OPS/c1.xhtml")
      else { throw Failure("Missing EPUB resource") }
      let page = String(decoding: chapter, as: UTF8.self)
      let lang = name == "zh" ? "zh-Hans" : "en"
      precondition(page.contains("xml:lang=\"\(lang)\""))
      precondition(package.spine.count == 3 && result.entries["OPS/paper.js"] == nil)
      let style = String(decoding: css, as: UTF8.self)
      precondition(!style.contains("background") && !style.contains("zy-controls"))
      precondition(!String(decoding: opf, as: UTF8.self).contains("scripted"))
      if name == "zh" {
        precondition(String(decoding: nav, as: UTF8.self).contains("c1.xhtml#s2"))
      }
      for key in result.entries.keys
      where ["xml", "opf", "ncx", "xhtml"].contains((key as NSString).pathExtension) {
        guard let bytes = result.read(key) else { throw Failure("Unreadable entry: " + key) }
        if key.hasSuffix(".xhtml") {
          let markup = String(decoding: bytes, as: UTF8.self)
          precondition(!markup.contains("<button") && !markup.contains("<script"))
        }
        let parser = XMLParser(data: bytes)
        parser.shouldResolveExternalEntities = false
        precondition(parser.parse(), "Invalid XML in " + key)
      }
      print("\(lang): title, navigation, native themes and XML passed")
    }
  }
}
