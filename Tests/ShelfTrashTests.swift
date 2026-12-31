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
    testBooksAfterAirDrop(a.url, b.url)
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
    // Interleave two editions in the input to exercise contiguous expansion.
    func rows(_ selecting: Bool, _ query: String = "", grouped: Bool = true, alpha: Bool = false)
      -> [EditionGroup]
    {
      EditionGroup.display(
        [a, c, b, d], grouped: grouped, selecting: selecting, query: query, focus: b.id,
        alphabetical: alpha)
    }
    let groups = rows(false)
    precondition(groups.count == 3 && groups[0].items.count == 2 && groups[0].main.id == b.id)
    let expandedRows = rows(true)
    precondition(expandedRows.map(\.main.id) == [a.id, b.id, c.id, d.id])
    precondition(expandedRows.allSatisfy { $0.items.count == 1 })
    precondition(expandedRows[0].editionNumber == 1 && expandedRows[1].editionNumber == 2)
    precondition(expandedRows[1].editionCount == 2 && expandedRows[2].editionCount == 1)
    precondition(rows(true, "Edition 2").map(\.main.id) == [b.id])
    precondition(rows(true, grouped: false).count == 4 && rows(false, grouped: false).count == 4)
    var selected = ShelfSelection(active: true)
    precondition(selected.targets(in: expandedRows).isEmpty)
    selected.toggle(a.stamp, visible: expandedRows.map(\.main.stamp), range: false)
    precondition(selected.targets(in: rows(true, alpha: true)).map(\.id) == [a.id])
    selected.filter(rows(true, "Edition 2").map(\.main.stamp))
    precondition(selected.stamps.isEmpty)
    selected = ShelfSelection()
    precondition(rows(selected.active).count == 3 && selected.targets(in: groups).isEmpty)
    print("Auto-expand, edition labels, regrouping, sorting and filtering passed.")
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
    let ungrouped = expandedRows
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

  // Drive the sharing delegate without sending a file or touching the real Books library.
  @MainActor private static func testBooksAfterAirDrop(_ first: URL, _ second: URL) {
    let key = BooksAfterAirDrop.key
    let prefs = UserDefaults.standard
    prefs.removeObject(forKey: key)
    defer { prefs.removeObject(forKey: key) }
    let model = Model()
    var opened = [URL]()
    func begin(_ file: URL) -> (NSSharingService, TransferFeedback) {
      let service = NSSharingService(title: "Test", image: NSImage(size: NSSize(width: 8, height: 8)),
                                     alternateImage: nil, handler: {})
      let feedback = TransferFeedback(model, service: service, copy: file) { opened.append($0) }
      return (service, feedback)
    }
    func drain() {
      RunLoop.current.run(until: Date().addingTimeInterval(0.12))
      precondition(model.transfers.isEmpty)
    }
    let (off, offFeedback) = begin(first)
    prefs.set(true, forKey: key)
    offFeedback.sharingService(off, didShareItems: [first])
    drain()
    precondition(opened.isEmpty)
    let (disabled, disabledFeedback) = begin(first)
    prefs.set(false, forKey: key)
    disabledFeedback.sharingService(disabled, didShareItems: [first])
    drain()
    precondition(opened.isEmpty)
    prefs.set(true, forKey: key)
    for code in [NSUserCancelledError, NSFileReadUnknownError] {
      let (failed, feedback) = begin(first)
      feedback.sharingService(failed, didFailToShareItems: [first],
                              error: NSError(domain: NSCocoaErrorDomain, code: code))
      drain()
      precondition(opened.isEmpty)
    }
    let (a, fa) = begin(first)
    let (b, fb) = begin(second)
    fb.sharingService(b, didShareItems: [second])
    fa.sharingService(a, didShareItems: [first])
    fa.sharingService(a, didShareItems: [first])
    drain()
    precondition(opened == [second, first])
    print("Mac Books opt-in, cancellation, failure, out-of-order and duplicate callbacks passed.")
  }
}
