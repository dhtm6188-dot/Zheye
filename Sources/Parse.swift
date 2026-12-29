import AppKit
import Foundation
import PDFKit
import Vision

struct Failure: LocalizedError {
  let detail: String
  init(_ detail: String) { self.detail = detail }
  var errorDescription: String? { detail }
}
struct Row {
  var s: String
  var x: CGFloat, y: CGFloat, end: CGFloat, h: CGFloat
  init(_ text: String, _ b: CGRect, box: CGRect) {
    s = text.trimmingCharacters(in: .whitespacesAndNewlines)
    x = (b.minX - box.minX) / box.width
    end = (b.maxX - box.minX) / box.width
    y = (box.maxY - b.midY) / box.height
    h = b.height / box.height
  }
  var edge: Bool { y < 0.115 || y > 0.89 }
  var signature: String {
    (y < 0.5 ? "a" : "b")
      + s.replacingOccurrences(
        of: "^[0-9０-９]+\\s+|\\s+[0-9０-９]+$", with: "", options: .regularExpression)
  }
}
struct Para {
  var text: String
  var heading: Bool = false
  var image: Int? = nil
  var englishReference = false
}
struct Manuscript {
  var languageHint: String? = nil
  var parts: [Para] = []
  var total = 0, scans = 0, images = 0
}
func median(_ a: [CGFloat], _ alt: CGFloat) -> CGFloat {
  a.isEmpty ? alt : a.sorted()[a.count / 2]
}
func raster(_ page: PDFPage, length: CGFloat) throws -> CGImage {
  let bounds = page.bounds(for: .cropBox)
  guard bounds.width > 0, bounds.height > 0 else {
    throw Failure(tr("原页尺寸异常。", "Invalid page size."))
  }
  let f = length / max(bounds.width, bounds.height)
  let rotated = page.rotation % 180 != 0
  let w = Int(((rotated ? bounds.height : bounds.width) * f).rounded())
  let h = Int(((rotated ? bounds.width : bounds.height) * f).rounded())
  guard
    let g = CGContext(
      data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
    let ref = page.pageRef
  else { throw Failure(tr("无法渲染原页。", "Could not render this page.")) }
  let box = CGRect(x: 0, y: 0, width: w, height: h)
  g.setFillColor(CGColor(gray: 1, alpha: 1))
  g.fill(box)
  g.scaleBy(x: f, y: f)
  g.concatenate(
    ref.getDrawingTransform(
      .cropBox, rect: CGRect(x: 0, y: 0, width: CGFloat(w) / f, height: CGFloat(h) / f), rotate: 0,
      preserveAspectRatio: true))
  g.drawPDFPage(ref)
  guard let img = g.makeImage() else {
    throw Failure(tr("无法生成原页图像。", "Could not generate the page image."))
  }
  return img
}
func nativeRows(_ page: PDFPage) -> [Row] {
  guard page.rotation == 0, let t = page.string as NSString?, t.length > 0 else { return [] }
  let box = page.bounds(for: .cropBox)
  var lines = [Row]()
  t.enumerateSubstrings(in: NSRange(location: 0, length: t.length), options: .byLines) {
    s, r, _, _ in
    guard let s = s, !s.isEmpty, let b = page.selection(for: r)?.bounds(for: page), b.width > 0,
      b.height > 0, b.intersects(box)
    else { return }
    let row = Row(s, b, box: box)
    if !row.s.isEmpty { lines.append(row) }
  }
  return lines
}
func scan(_ page: PDFPage) throws -> [Row] {
  let im = try raster(page, length: 2300)
  let r = VNRecognizeTextRequest()
  r.recognitionLevel = .accurate
  r.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
  r.usesLanguageCorrection = false
  try VNImageRequestHandler(cgImage: im, options: [:]).perform([r])
  return (r.results ?? []).compactMap { obs in
    guard let s = obs.topCandidates(1).first?.string, !s.isEmpty else { return nil }
    var clean = s
    if s.range(of: "[一-龥]", options: .regularExpression) != nil {
      if clean.hasPrefix("〞") || clean.hasPrefix("”") || clean.hasPrefix("\"") {
        clean = "“" + String(clean.dropFirst())
      }
      if clean.hasSuffix("“") || clean.hasSuffix("\"") { clean = String(clean.dropLast()) + "”" }
    }
    return Row(clean, obs.boundingBox, box: CGRect(x: 0, y: 0, width: 1, height: 1))
  }
}
func endedBefore(_ s: String) -> Bool { "」』。！？….”’!?：:；;\"".contains(s.last ?? " ") }
func combine(_ a: String, _ b: String) -> String {
  guard let l = a.last, let r = b.first else { return a + b }
  if l == "-", r.isASCII && r.isLowercase { return String(a.dropLast()) + b }
  let space = l.isASCII && r.isASCII && !",.;:!?)］".contains(r) && !"([-/".contains(l)
  return a + (space ? " " : "") + b
}
func assemble(_ pages: [[Row]], _ ocr: Int) -> Manuscript {
  var counts = [String: Int]()
  for p in pages {
    for key in Set(p.filter { $0.edge && $0.s.count < 55 }.map { $0.signature }) {
      counts[key, default: 0] += 1
    }
  }
  let threshold = max(2, min(5, (pages.count + 3) / 4))
  var book = Manuscript(total: pages.count, scans: ocr)
  var last: Row?
  var lastPage = -1
  var previousRight: CGFloat = 0.9
  let repeating = Array(
    Dictionary(
      grouping: pages.flatMap { $0 }.filter {
        $0.edge && $0.s.count < 50 && counts[$0.signature, default: 0] >= threshold
      }, by: { $0.signature }
    ).values.compactMap { $0.first })
  let number = "^[-—·•－ ]*(?:第\\s*)?[0-9０-９]{1,5}(?:\\s*/\\s*[0-9]+|\\s*页)?[-—·•－ ]*$"
  let chapter =
    "^(?:第[零〇一二三四五六七八九十百千万两0-9０-９]+[部卷篇章节回集]|(?:序言|序章|前言|引言|尾声|後記|后记|附录|目錄|目录)$|(?:Chapter|CHAPTER)\\s+[0-9IVX]+\\b)"
  let sizes = pages.flatMap { $0 }.filter { !$0.edge && $0.s.count > 8 }.map { $0.h }
  let base = median(sizes, 0.022)
  for (i, p) in pages.enumerated() {
    let filtered = p.filter { l in
      if !l.edge { return true }
      if l.s.range(of: chapter, options: .regularExpression) != nil && l.h >= base * 0.90 {
        return true
      }
      if l.s.range(of: number, options: .regularExpression) != nil { return false }
      if l.s.count < 55 && l.h < base * 1.2 && counts[l.signature, default: 0] >= threshold {
        return false
      }
      if l.s.count < 30 && (l.y < 0.07 || l.y > 0.93)
        && repeating.contains(where: {
          abs($0.y - l.y) < 0.009 && abs($0.x - l.x) < 0.018 && abs($0.end - l.end) < 0.02
            && $0.s.prefix(2) == l.s.prefix(2)
        })
      {
        return false
      }
      return true
    }.sorted { $0.y < $1.y }
    var rows = [Row]()
    for l in filtered {
      if var prev = rows.last, abs(l.y - prev.y) < min(l.h, prev.h) * 0.48 {
        if l.s == prev.s && abs(prev.x - l.x) < 0.01 { continue }
        let left = prev.x < l.x ? prev : l
        let right = prev.x < l.x ? l : prev
        prev.s = combine(left.s, right.s)
        prev.x = left.x
        prev.end = max(left.end, right.end)
        rows[rows.count - 1] = prev
      } else {
        rows.append(l)
      }
    }
    guard !rows.isEmpty else {
      book.parts.append(Para(text: "", image: i))
      book.images += 1
      last = nil
      continue
    }
    let h = median(rows.filter { $0.s.count > 7 }.map { $0.h }, base)
    let xs = rows.map { $0.x }.sorted()
    let ends = rows.map { $0.end }.sorted()
    let left = xs[0]
    let right = max(0.72, ends[ends.count * 9 / 10])
    let pitch = median(
      zip(rows.dropFirst(), rows).map { $0.y - $1.y }.filter { $0 > 0 && $0 < 3 * h }, 1.6 * h)
    for l in rows {
      let punctuated =
        l.s.range(of: "[。？！，；]", options: .regularExpression) != nil || l.s.hasSuffix("。")
      let title =
        l.s.count <= 45
        && ((!punctuated && l.s.range(of: chapter, options: .regularExpression) != nil)
          || (l.h > h * 1.27 && l.h > base * 1.13 && l.s.count < 35
            && !("。？！；，".contains(l.s.last ?? " "))))
      var join = false
      if let prev = last, !title, book.parts.last?.heading == false {
        let indented =
          l.x > left + 0.027 && l.x - left < 0.14 && (l.x > prev.x + 0.018 || endedBefore(prev.s))
        let full = prev.end > previousRight - 0.053
        let ended = "」』。！？….”’!?：:；;\"".contains(prev.s.last ?? " ")
        let gap = lastPage == i && l.y - prev.y > max(pitch * 1.32, h * 2.05)
        join = !gap && !indented && (full || (!ended && prev.end > previousRight - 0.15))
        if ended && ("“「『".contains(l.s.first ?? " ") || (lastPage != i && !full)) { join = false }
      }
      if join {
        let n = book.parts.count - 1
        if let end = book.parts[n].text.last {
          book.parts[n].text.removeLast()
          book.parts[n].text.append(combine(String(end), l.s))
        } else {
          book.parts[n].text = l.s
        }
      } else {
        book.parts.append(Para(text: l.s, heading: title))
      }
      last = l
      lastPage = i
      previousRight = right
    }
  }
  return book
}
func parse(_ doc: PDFDocument, force: Bool, progress: (Int, Int, Bool) throws -> Void) throws
  -> Manuscript
{
  guard !doc.isLocked, doc.allowsCopying else {
    throw Failure(tr("文件受保护，请选择允许提取文字的 PDF。", "Choose a PDF that permits text extraction."))
  }
  guard doc.pageCount > 0 else { throw Failure(tr("没有找到可用的页面。", "No pages found.")) }
  var pages = [[Row]]()
  var count = 0
  for i in 0..<doc.pageCount {
    try autoreleasepool {
      guard let page = doc.page(at: i) else {
        throw Failure(tr("无法读取原书第 \(i+1) 页。", "Could not read page \(i+1)."))
      }
      try progress(i, doc.pageCount, false)
      var rows = force ? [] : nativeRows(page)
      let chars = rows.map { $0.s }.joined()
      let broken = chars.unicodeScalars.filter {
        $0.value == 0xfffd || (0xe000...0xf8ff).contains($0.value)
      }.count
      let sparse = chars.count < 32 || rows.allSatisfy { $0.edge }
      if force || sparse || broken > chars.count / 12 {
        try progress(i, doc.pageCount, true)
        let scanned = (try? scan(page)) ?? []
        count += 1
        if force || broken > chars.count / 12
          || scanned.map({ $0.s.count }).reduce(0, +) > chars.count + 4
        {
          rows = scanned
        }
      }
      pages.append(rows)
    }
  }
  return assemble(pages, count)
}
