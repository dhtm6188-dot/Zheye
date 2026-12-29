import Foundation

// A separate, explicit text-only edition. Never rewrite the imported archive.
func epubText(_ file: URL, progress: (Int, Int) throws -> Void) throws -> Manuscript {
  let z = try Archive(file)
  let bad = Failure(
    tr("无法完整提取这本 EPUB 的正文。请使用可复制的文字版。", "Cannot extract this EPUB. Use a readable text edition."))
  guard z.entries["META-INF/encryption.xml"] == nil, z.entries["META-INF/signatures.xml"] == nil,
    let opf = BookXML(z.read("META-INF/container.xml"))?.opf,
    let package = BookXML(z.read(opf)), !package.spine.isEmpty
  else { throw bad }
  var book = Manuscript()
  var bytes = 0
  let blocks: Set<String> = [
    "h1", "h2", "h3", "h4", "h5", "h6", "p", "div", "section", "li", "blockquote", "br", "tr", "td",
    "article", "hr", "dd", "dt",
  ]
  let skip: Set<String> = [
    "script", "style", "nav", "svg", "audio", "video", "iframe", "object", "noscript", "rt", "rp",
  ]
  for (i, id) in package.spine.enumerated() {
    try progress(i, package.spine.count)
    guard let href = package.href[id], let data = z.read(member(opf, href), limit: 12_000_000),
      let raw = String(data: data, encoding: .utf8),
      !raw.localizedCaseInsensitiveContains("<!ENTITY")
    else { throw bad }
    bytes += data.count
    guard bytes < 120_000_000 else { throw bad }
    try autoreleasepool {
      let dom = try XMLDocument(
        data: data, options: [.nodeLoadExternalEntitiesNever, .nodePreserveWhitespace])
      guard
        let body = dom.rootElement()?.children?.compactMap({ $0 as? XMLElement }).first(where: {
          $0.localName == "body"
        })
      else { throw bad }
      var text = ""
      func flush(_ heading: Bool) {
        let clean = text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if !clean.isEmpty { book.parts.append(Para(text: clean, heading: heading)) }
        text = ""
      }
      func visit(_ element: XMLElement, _ depth: Int, _ heading: Bool) throws {
        guard depth < 100 else { throw bad }
        let name = element.localName?.lowercased() ?? ""
        let style = element.attribute(forName: "class")?.stringValue ?? ""
        guard !skip.contains(name), !["back", "zy-controls"].contains(style),
          element.attribute(forName: "hidden") == nil
        else { return }
        let block = blocks.contains(name)
        let title = heading || name == "h1" || name == "h2"
        if block { flush(heading) }
        for node in element.children ?? [] {
          if let tag = node as? XMLElement {
            try visit(tag, depth + 1, title)
          } else if node.kind == .text {
            text += node.stringValue ?? ""
          }
        }
        if block { flush(title) }
      }
      try visit(body, 0, false)
      flush(false)
    }
  }
  guard book.parts.contains(where: { !$0.heading && !$0.text.isEmpty }) else { throw bad }
  return book
}
