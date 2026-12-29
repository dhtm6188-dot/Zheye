import Foundation

struct EditionGroup: Identifiable {
  let id: String
  let items: [LibraryBook]
  let main: LibraryBook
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
