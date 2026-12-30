import Foundation

struct EditionGroup: Identifiable {
  let id: String
  let items: [LibraryBook]
  let main: LibraryBook
  var editionNumber = 1
  var editionCount = 1

  // Keep every edition next to its siblings during removal without changing the
  // user's stored grouping preference. Search still filters individual files.
  static func display(
    _ catalog: [LibraryBook], grouped: Bool, selecting: Bool,
    query: String, focus: String, alphabetical: Bool
  ) -> [EditionGroup] {
    let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
    var buckets = [String: [LibraryBook]]()
    var order = [String]()
    for book in catalog {
      let key = (grouped || selecting) && book.info.title != "未命名书籍" ? book.key : book.id
      if buckets[key] == nil { order.append(key) }
      buckets[key, default: []].append(book)
    }
    if alphabetical {
      order.sort { left, right in
        let a = buckets[left]?.first?.info.title ?? ""
        let b = buckets[right]?.first?.info.title ?? ""
        return a.localizedStandardCompare(b) == .orderedAscending
      }
    }
    func matches(_ book: LibraryBook) -> Bool {
      term.isEmpty
        || [book.info.title, book.info.subtitle, book.info.author, book.caption, book.id]
          .contains { $0.localizedCaseInsensitiveContains(term) }
    }
    var results = [EditionGroup]()
    for key in order {
      guard let books = buckets[key] else { continue }
      if selecting {
        for (index, book) in books.enumerated() where matches(book) {
          results.append(
            EditionGroup(
              id: book.id, items: [book], main: book,
              editionNumber: index + 1, editionCount: books.count))
        }
      } else {
        let matched = books.filter(matches)
        guard let main = matched.first(where: { $0.id == focus }) ?? matched.first else { continue }
        results.append(EditionGroup(id: key, items: books, main: main))
      }
    }
    return results
  }
}

// Selection follows a specific edition, never a grid position or just a title.
struct ShelfSelection {
  var active = false
  private(set) var stamps = Set<String>()
  private var anchor: String?

  init(active: Bool = false) { self.active = active }

  mutating func toggle(_ stamp: String, visible: [String], range: Bool) {
    guard let end = visible.firstIndex(of: stamp) else { return }
    active = true
    if range, let anchor, let start = visible.firstIndex(of: anchor) {
      stamps.formUnion(visible[min(start, end)...max(start, end)])
    } else {
      if !stamps.insert(stamp).inserted { stamps.remove(stamp) }
      anchor = stamp
    }
  }
  mutating func selectAll(_ visible: [String]) {
    active = true
    stamps = Set(visible)
    anchor = visible.first
  }
  mutating func filter(_ visible: [String]) {
    stamps.formIntersection(visible)
    if let anchor, !stamps.contains(anchor) { self.anchor = nil }
  }
  func selected(in groups: [EditionGroup]) -> [EditionGroup] {
    groups.filter { stamps.contains($0.main.stamp) }
  }
  // Only checked, currently visible editions may be moved, even after a search or regrouping.
  func targets(in groups: [EditionGroup]) -> [LibraryBook] {
    guard active else { return [] }
    return selected(in: groups).map(\.main)
  }
}
