import Foundation

enum ChineseMode: String, CaseIterable {
  case original, simplified, mainland
  static let key = "zheye.chineseMode"
  static var preferred: Self {
    Self(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .simplified
  }
  var label: String {
    switch self {
    case .original: return tr("保留原文", "Keep original")
    case .simplified: return tr("繁体转简体 · 保留原用词", "Simplify characters only")
    case .mainland: return tr("繁体转简体 · 改用大陆常用词", "Simplify and adapt regional terms")
    }
  }
  var example: String {
    switch self {
    case .original: return tr("保留原书的字形和用词。", "Use the original characters and words.")
    case .simplified: return tr("軟體、滑鼠 → 软体、滑鼠", "軟體 → 软体 · Keep the wording")
    case .mainland: return tr("軟體、滑鼠 → 软件、鼠标", "軟體 → 软件 · Use mainland terms")
    }
  }
}

// Unicode scalar keys avoid normalizing unrelated accent sequences and emoji.
// The longest match protects words such as 乾隆 and 乾坤 from the single 乾 rule.
private struct WordMap {
  struct Node {
    var edges = [UInt32: Int]()
    var value: String?
  }
  var nodes = [Node()]
  init(_ dir: URL, _ names: [String]) throws {
    for name in names {
      let file = dir.appendingPathComponent(name + ".tsv")
      let table = try String(contentsOf: file, encoding: .utf8)
      for line in table.split(whereSeparator: { $0.isNewline }) {
        let pair = line.split(separator: "\t", maxSplits: 1)
        guard pair.count == 2, let value = pair[1].split(separator: " ").first else {
          throw Failure(tr("本地词典损坏。", "The local dictionary is damaged."))
        }
        var index = 0
        for u in pair[0].unicodeScalars {
          if let next = nodes[index].edges[u.value] {
            index = next
          } else {
            let child = nodes.count
            nodes[index].edges[u.value] = child
            nodes.append(Node())
            index = child
          }
        }
        nodes[index].value = String(value)
      }
    }
  }
  func apply(_ text: String) -> String {
    let scalars = text.unicodeScalars
    var i = scalars.startIndex
    var result = String()
    result.reserveCapacity(text.utf8.count)
    while i < scalars.endIndex {
      var j = i
      var end = i
      var node = 0
      var match: String?
      while j < scalars.endIndex, let next = nodes[node].edges[scalars[j].value] {
        node = next
        scalars.formIndex(after: &j)
        if let value = nodes[node].value {
          end = j
          match = value
        }
      }
      if let match {
        result.append(match)
        i = end
      } else {
        result.unicodeScalars.append(scalars[i])
        scalars.formIndex(after: &i)
      }
    }
    return result
  }
}

struct ChineseText {
  private let normalized: WordMap
  private let simplified: WordMap
  private let terms: WordMap
  private static let tables: Result<Self, Error> = Result {
    #if TESTING && !BUNDLE_TEST
      let url = URL(fileURLWithPath: "Resources/Chinese", isDirectory: true)
    #else
      guard let base = Bundle.main.resourceURL else { throw Failure("Missing resources") }
      let url = base.appendingPathComponent("Chinese", isDirectory: true)
    #endif
    return Self(
      normalized: try WordMap(url, ["CJK_Compatibility_Ideographs"]),
      simplified: try WordMap(url, ["TSCharacters", "TSPhrases", "Context"]),
      terms: try WordMap(url, ["HKPhrasesRev", "TWPhrasesRev", "Regional"]))
  }
  static func required() throws -> Self {
    do { return try tables.get() } catch {
      throw Failure(
        tr("本机词典不可用，请重新安装折页或选择保留原文。", "Dictionary unavailable. Reinstall or choose Keep original."))
    }
  }
  func convert(_ value: String, _ mode: ChineseMode) -> String {
    guard mode != .original, value.unicodeScalars.contains(where: { $0.value >= 0x3400 }) else {
      return value
    }
    let normal = normalized.apply(value)
    return simplified.apply(mode == .mainland ? terms.apply(normal) : normal)
  }
}

struct TextSource {
  var book: Manuscript
  var info: BookInfo
  func converted(_ mode: ChineseMode, cancel: Progress) throws -> Self {
    if mode == .original { return self }
    let rules = try ChineseText.required()
    var out = self
    var changed = false
    for i in book.parts.indices {
      if cancel.isCancelled { throw CancellationError() }
      let p = book.parts[i]
      guard p.image == nil else { continue }
      let text = rules.convert(p.text, mode)
      if p.text != text {
        changed = true
        out.book.parts[i].text = text
      }
    }
    out.info.title = rules.convert(info.title, mode)
    out.info.author = rules.convert(info.author, .simplified)
    out.info.subtitle = rules.convert(info.subtitle, mode)
    if changed || out.info.title != info.title { out.info.cover = nil }
    return out
  }
}

extension Model {
  var englishBook: Bool {
    guard let input = originalText else { return false }
    let sample = input.book.parts.prefix(80).map(\.text).joined().prefix(6000)
    let latin = sample.filter { $0.isASCII && $0.isLetter }.count
    return latin >= 12 && latin > sample.filter { !$0.isASCII && $0.isLetter }.count
  }

  func acceptEdits(_ info: BookInfo) {
    if info != details {
      result = nil
      if !isTranslation {
        if info.title != details?.title { originalText?.info.title = info.title }
        if info.author != details?.author { originalText?.info.author = info.author }
      }
    }
    details = info
    name = info.title
  }

  func setChinese(_ next: ChineseMode) {
    guard !working, !sending, !importing else { return }
    guard let input = originalText, ready else {
      chineseMode = next
      UserDefaults.standard.set(next.rawValue, forKey: ChineseMode.key)
      return
    }
    let work = Progress(totalUnitCount: 1)
    cancel = work
    task?.cancel()
    generation += 1
    working = true
    value = 0
    message = tr("正在转换文字", "Converting text")
    queue.async {
      do {
        let output = try input.converted(next, cancel: work)
        if work.isCancelled { throw CancellationError() }
        DispatchQueue.main.async {
          self.chineseMode = next
          UserDefaults.standard.set(next.rawValue, forKey: ChineseMode.key)
          self.isTranslation = false
          self.includeEnglish = false
          self.translatedText = nil
          self.manuscript = output.book
          self.details = output.info
          self.name = output.info.title
          self.reflow(now: true)
        }
      } catch {
        DispatchQueue.main.async {
          self.working = false
          self.message = ""
          if !(error is CancellationError) { self.notice = error.localizedDescription }
        }
      }
    }
  }
}
