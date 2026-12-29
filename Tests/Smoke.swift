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
    let traditional = "乾隆年間，臺灣的電腦軟體、網路、滑鼠、計程車和印表機。"
    let expected = "乾隆年间，台湾的电脑软体、网路、滑鼠、计程车和印表机。"
    let normalized = "乾隆年间，台湾的电脑软件、网络、鼠标、出租车和打印机。"
    let rules = try ChineseText.required()
    precondition(rules.convert(traditional, .original) == traditional)
    precondition(rules.convert(traditional, .simplified) == expected)
    precondition(rules.convert(traditional, .mainland) == normalized)
    precondition(rules.convert("乾杯、乾坤、著作、看著、理髮。 A&B 123", .simplified) == "干杯、乾坤、著作、看着、理发。 A&B 123")
    precondition(rules.convert("的士、巴士、雪櫃、手提電話", .mainland) == "出租车、公交车、冰箱、手机")
    precondition(rules.convert("勇敢的士兵和軟體動物", .mainland) == "勇敢的士兵和软体动物")
    let input = TextSource(
      book: Manuscript(parts: [
        Para(text: "第一章 網路", heading: true), Para(text: traditional), Para(text: "", image: 0),
      ]), info: BookInfo(title: "閱讀與電腦", author: "孫武"))
    let derived = try input.converted(.simplified, cancel: Progress(totalUnitCount: 1))
    precondition(derived.book.parts[0].heading && derived.book.parts[0].text == "第一章 网路")
    precondition(derived.book.parts[1].text == expected && derived.book.parts[2].image == 0)
    precondition(derived.info.title == "阅读与电脑" && derived.info.author == "孙武")
    precondition(input.book.parts[1].text == traditional)
    let localized = root.appendingPathComponent("simplified.epub")
    try makeEPUB(derived.book, title: derived.info.title, look: Look(), to: localized, source: doc)
    { _ in }
    let localizedArchive = try Archive(localized)
    let cnPage = String(decoding: localizedArchive.read("OPS/c1.xhtml")!, as: UTF8.self)
    let cnTOC = String(decoding: localizedArchive.read("OPS/nav.xhtml")!, as: UTF8.self)
    precondition(cnPage.contains(expected) && cnPage.contains("<img") && cnTOC.contains("第一章 网路"))
    let translated = Manuscript(
      languageHint: "zh-Hans", parts: [Para(text: "第一章", heading: true), Para(text: "渡船到岸。")])
    let english = Manuscript(parts: [
      Para(text: "Chapter 1", heading: true), Para(text: "The ferry came in."),
    ])
    let paired = pairedBook(translated, original: english)
    precondition(paired.parts.count == 4 && paired.parts[3].englishReference)
    let bilingual = root.appendingPathComponent("bilingual.epub")
    try makeEPUB(paired, title: "双语", look: Look(), to: bilingual) { _ in }
    let bilingualArchive = try Archive(bilingual)
    let pageText = String(decoding: bilingualArchive.read("OPS/c1.xhtml")!, as: UTF8.self)
    precondition(
      pageText.contains("渡船到岸。") && pageText.contains("The ferry came in.")
        && pageText.contains("xml:lang=\"en\""))
    let stop = Progress(totalUnitCount: 1)
    stop.cancel()
    do {
      _ = try input.converted(.mainland, cancel: stop)
      preconditionFailure()
    } catch is CancellationError {}
    if #available(macOS 15, *) {
      let text = String(repeating: "Read this passage. Next sentence! ", count: 100)
      let chunks = LocalEnglish.chunks(text)
      precondition(chunks.joined() == text && chunks.allSatisfy { $0.count <= 400 })
    }
    print("Local conversion, original text, metadata, cancellation and segmentation passed")
    let text = String(repeating: "渡船到岸的时候，雨刚好停了。", count: 32)
    let groups = readingGroups(text, true)
    precondition(groups.count > 1 && groups.joined() == text)
    precondition(readingGroups(text, false) == [text])
    let quoted = "“" + text + "”"
    precondition(readingGroups(quoted, true) == [quoted])
    let controls = #"<div class="zy-controls" role="group"><button>Paper</button></div>"#
    let old =
      #"<script type="text/javascript" src="paper.js"></script>"#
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
      let extracted = try epubText(url) { _, _ in }
      precondition(
        extracted.parts.contains { $0.text == (name == "zh" ? "天晴了。" : "At last, a reply.") })
      precondition(!extracted.parts.contains { $0.text == "全书目录" })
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
