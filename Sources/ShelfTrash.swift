import Foundation

// Keep only the locations from this particular Trash operation. Never empty Trash.
struct ShelfTrash {
  struct Move {
    let original: URL
    let trashed: URL
    let fileID: UInt64
  }
  let moves: [Move]
  let selection: String

  private static func identity(_ url: URL) throws -> UInt64 {
    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
    guard attrs[.type] as? FileAttributeType == .typeRegular,
      let id = attrs[.systemFileNumber] as? NSNumber
    else { throw changed }
    return id.uint64Value
  }

  private static var changed: Failure {
    Failure(tr("文件已变动，请刷新书架后重新选择。", "Files changed. Refresh the shelf and select again."))
  }

  // Recreate URLs to avoid relying on resource values cached by the shelf scan.
  static func move(_ books: [LibraryBook], selected: String) throws -> Self {
    let root = try localFolder()
    let fs = FileManager.default
    guard !books.isEmpty, root.resolvingSymlinksInPath().path == root.path,
      books.contains(where: { $0.id == selected }),
      Set(books.map(\.id)).count == books.count
    else { throw changed }
    var pending = [(URL, UInt64)]()
    for book in books {
      let file = root.appendingPathComponent(book.id)
      guard file.path == book.url.path, file.pathExtension.lowercased() == "epub",
        !book.id.hasPrefix("."), bookStamp(file) == book.stamp
      else { throw changed }
      pending.append((file, try identity(file)))
      let card = try recordURL(book.stamp)
      if fs.fileExists(atPath: card.path) { pending.append((card, try identity(card))) }
    }

    var completed = [Move]()
    do {
      for (file, id) in pending {
        guard try identity(file) == id else { throw changed }
        var dest: NSURL?
        try fs.trashItem(at: file, resultingItemURL: &dest)
        guard let dest = dest as URL? else { throw changed }
        completed.append(Move(original: file, trashed: dest, fileID: id))
      }
    } catch {
      do { try Self(moves: completed, selection: selected).restore() } catch {
        throw Failure(tr("部分文件已移到废纸篓，请在访达中检查。", "Some files were moved. Check Trash in Finder."))
      }
      throw error
    }
    return Self(moves: completed, selection: selected)
  }

  func restore() throws {
    let fs = FileManager.default
    for move in moves {
      guard !fs.fileExists(atPath: move.original.path),
        try Self.identity(move.trashed) == move.fileID
      else {
        throw Failure(
          tr(
            "文件已经变动，无法安全撤销。请查看废纸篓。",
            "Files changed. Check Trash to restore them manually."))
      }
    }
    for move in moves.reversed() {
      try fs.moveItem(at: move.trashed, to: move.original)
    }
  }
}

extension Model {
  var canChangeShelf: Bool {
    !working && !importing && !sending && !importComplete && stageTitle.isEmpty
  }

  func trashEditions(_ books: [LibraryBook], selected: String) {
    guard canChangeShelf else {
      busyAlert()
      return
    }
    let current = Dictionary(uniqueKeysWithValues: catalog.map { ($0.stamp, $0) })
    guard !books.isEmpty,
      books.allSatisfy({ book in
        current[book.stamp]?.url == book.url && current[book.stamp]?.info == book.info
      })
    else {
      refresh()
      notice = tr("书架已变动，请重新选择。", "Shelf changed. Select again.")
      return
    }
    importing = true
    stageTitle = tr("移到废纸篓", "Moving to Trash")
    activityName = books.first?.info.title ?? ""
    message = tr("正在更新本机书架", "Updating local shelf")
    toast = ""
    shelfQueue.async {
      let outcome = Result { try ShelfTrash.move(books, selected: selected) }
      DispatchQueue.main.async {
        self.importing = false
        self.stageTitle = ""
        self.message = ""
        switch outcome {
        case .success(let operation):
          let ids = Set(books.map(\.id))
          if let file = self.result, books.contains(where: { $0.url == file }) { self.result = nil }
          if let id = self.preferID, ids.contains(id) { self.preferID = nil }
          let neighbor = self.catalog.first { $0.key == books.first?.key && !ids.contains($0.id) }
          self.catalog.removeAll { ids.contains($0.id) }
          self.saved.removeAll { ids.contains($0.lastPathComponent) }
          self.focusID = neighbor?.id ?? self.catalog.first?.id ?? ""
          self.report(
            books.count == 1
              ? tr("已移到废纸篓", "Moved to Trash")
              : tr("已将 \(books.count) 份书籍移到废纸篓", "Moved \(books.count) copies to Trash"),
            undo: operation)
        case .failure(let error):
          self.notice = error.localizedDescription
        }
        self.refresh()
      }
    }
  }

  func undoShelfTrash() {
    guard canChangeShelf, let operation = trashUndo else { return }
    trashUndo = nil
    toast = ""
    importing = true
    stageTitle = tr("恢复书籍", "Restoring books")
    activityName = ""
    message = tr("正在更新本机书架", "Updating local shelf")
    shelfQueue.async {
      let outcome = Result { try operation.restore() }
      DispatchQueue.main.async {
        self.importing = false
        self.stageTitle = ""
        self.message = ""
        switch outcome {
        case .success:
          self.preferID = operation.selection
          self.report(tr("已恢复到书架", "Restored to shelf"))
        case .failure(let error): self.notice = error.localizedDescription
        }
        self.refresh()
      }
    }
  }
}
