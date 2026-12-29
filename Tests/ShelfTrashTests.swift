// Run in the isolated sandbox created by test-trash.sh. No access to the real shelf.
import AppKit
import Foundation

@main struct ShelfTrashTests {
  @MainActor static func main() throws {
    let fm = FileManager.default
    let folder = try localFolder()
    guard Bundle.main.bundleIdentifier == "local.zheye.shelftest",
      folder.path.contains("/Containers/local.zheye.shelftest/")
    else { throw Failure("Refusing to test outside the disposable shelf.") }
    let prefix = UUID().uuidString
    var files = [URL]()
    defer {
      for file in files where fm.fileExists(atPath: file.path) {
        try? fm.removeItem(at: file)
      }
    }
    func fixture(_ number: Int) throws -> LibraryBook {
      let url = folder.appendingPathComponent("\(prefix)-\(number).epub")
      let title = "Test \(prefix) " + (number <= 2 ? "group" : String(number))
      try makeEPUB(Manuscript(parts: [Para(text: "Hello")]), title: title, look: Look(), to: url) {
        _ in
      }
      files.append(url)
      try remember(BookInfo(title: title, edition: "Edition \(number)"), for: url)
      files.append(try recordURL(bookStamp(url)))
      return readCard(url)
    }
    let a = try fixture(1)
    let b = try fixture(2)
    let first = try Data(contentsOf: a.url)
    let single = try ShelfTrash.move([a], selected: a.id)
    precondition(!fm.fileExists(atPath: a.url.path) && fm.fileExists(atPath: b.url.path))
    try single.restore()
    let restored = try Data(contentsOf: a.url)
    precondition(restored == first && readCard(a.url).info == a.info)
    let both = try ShelfTrash.move([a, b], selected: b.id)
    precondition(files.allSatisfy { !fm.fileExists(atPath: $0.path) })
    try both.restore()
    precondition(files.allSatisfy { fm.fileExists(atPath: $0.path) })
    let c = try fixture(3)
    let d = try fixture(4)
    let groups = [
      EditionGroup(id: a.key, items: [a, b], main: b),
      EditionGroup(id: c.key, items: [c], main: c),
      EditionGroup(id: d.key, items: [d], main: d),
    ]
    let visible = groups.map { $0.main.stamp }
    var picked = ShelfSelection(active: true)
    precondition(picked.stamps.isEmpty)
    picked.toggle(b.stamp, visible: visible, range: false)
    picked.toggle(d.stamp, visible: visible, range: true)
    precondition(picked.selected(in: groups).count == 3)
    picked.toggle(d.stamp, visible: visible, range: false)
    let normal = picked.targets(in: groups)
    precondition(normal.map(\.id) == [b.id, c.id])
    precondition(picked.targets(in: [groups[1]]).map(\.id) == [c.id])
    let ungrouped = [a, b, c, d].map { EditionGroup(id: $0.id, items: [$0], main: $0) }
    precondition(picked.targets(in: ungrouped).map(\.id) == [b.id, c.id])
    picked.toggle(a.stamp, visible: ungrouped.map { $0.main.stamp }, range: false)
    let expanded = picked.targets(in: ungrouped)
    precondition(expanded.map(\.id) == [a.id, b.id, c.id])
    precondition(picked.targets(in: groups).map(\.id) == [b.id, c.id])
    picked = ShelfSelection(active: true)
    precondition(picked.targets(in: groups).isEmpty)
    let operation = try ShelfTrash.move(normal, selected: b.id)
    precondition(fm.fileExists(atPath: a.url.path) && fm.fileExists(atPath: d.url.path))
    precondition(!fm.fileExists(atPath: b.url.path) && !fm.fileExists(atPath: c.url.path))
    try operation.restore()
    precondition(readCard(b.url).info == b.info && readCard(c.url).info == c.info)
    let allVersions = try ShelfTrash.move(expanded, selected: b.id)
    precondition(
      fm.fileExists(atPath: d.url.path)
        && expanded.allSatisfy { !fm.fileExists(atPath: $0.url.path) })
    try allVersions.restore()
    picked.selectAll(visible)
    picked.filter([c.stamp])
    precondition(picked.selected(in: groups).map(\.id) == [c.key])
    picked.selectAll([])
    precondition(picked.stamps.isEmpty)
    print("Batch, range, filters, selected editions and group undo passed.")
    try Data("changed".utf8).write(to: b.url, options: .atomic)
    do {
      _ = try ShelfTrash.move([a, b], selected: a.id)
      preconditionFailure("Stale edition should be rejected before the first move")
    } catch is Failure {}
    precondition(files.allSatisfy { fm.fileExists(atPath: $0.path) })
    print("Shelf Trash, group selection, restore and stale-file checks passed.")
  }
}
