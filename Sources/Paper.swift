import AppKit
import CoreText
import PDFKit

enum PageTheme: String, CaseIterable {
  case paper = "舒读"
  case tea = "护眼"
  case night = "夜读"
  var label: String {
    switch self {
    case .paper: return tr(rawValue, "Paper")
    case .tea: return tr(rawValue, "Sage")
    case .night: return tr(rawValue, "Night")
    }
  }
  var tip: String {
    switch self {
    case .paper:
      return tr("本机预览 · 舒读跟随 Apple 图书的明暗设置。", "Paper follows the appearance in Apple Books.")
    case .tea: return tr("本机预览 · 书内点「护眼」使用淡绿纸色。", "Tap Sage in the book for a soft green tint.")
    case .night:
      return tr("本机预览 · 在书内或图书的主题菜单切换夜读。", "Choose Night in the book or use reader themes.")
    }
  }
}
struct Look: Equatable {
  var size = 19.0
  var pitch = 1.7
  var easy = true
  var margin = 28.0
  var theme: PageTheme = .paper
  var night: Bool { theme == .night }
  var serif = false
  var font: CTFont {
    CTFontCreateWithName(
      (serif ? "STSongti-SC-Regular" : "PingFangSC-Regular") as CFString, size, nil)
  }
  var ink: CGColor {
    theme == .tea
      ? CGColor(srgbRed: 34 / 255, green: 55 / 255, blue: 44 / 255, alpha: 1)
      : gray(night ? 0.84 : 0.065)
  }
  var hint: CGColor {
    theme == .tea
      ? CGColor(srgbRed: 77 / 255, green: 101 / 255, blue: 84 / 255, alpha: 1)
      : gray(night ? 0.60 : 0.56)
  }
  func gray(_ g: Double) -> CGColor {
    CGColor(srgbRed: g + 0.014, green: g, blue: g - 0.01, alpha: 1)
  }
}
// Use complete sentences only. Keep quoted and parenthesized text intact.
func readingGroups(_ line: String, _ enabled: Bool) -> [String] {
  guard enabled, line.count > 126, line.range(of: "[一-龥]", options: .regularExpression) != nil
  else { return [line] }
  let endings: [Character: Character] = [
    "“": "”", "‘": "’", "《": "》", "（": "）", "「": "」", "『": "』", "(": ")", "【": "】",
  ]
  let letters = Array(line)
  var stack = [Character]()
  var cuts = [Int]()
  for (j, ch) in letters.enumerated() {
    if let end = endings[ch] { stack.append(end) } else if stack.last == ch { stack.removeLast() }
    if stack.isEmpty
      && ("。！？".contains(ch) || ("”」』".contains(ch) && j > 0 && "。！？".contains(letters[j - 1])))
    {
      cuts.append(j + 1)
    }
  }
  var start = 0
  var parts = [String]()
  while letters.count - start > 120 {
    guard
      let split = cuts.filter({ $0 >= start + 40 && $0 <= letters.count - 28 }).min(by: {
        abs($0 - start - 77) < abs($1 - start - 77)
      })
    else { break }
    parts.append(String(letters[start..<split]))
    start = split
  }
  parts.append(String(letters[start...]))
  return parts.joined() == line ? parts : [line]
}
struct Leaf {
  var caption: String
  var lines: [(String, Double)] = []
  var original: Int?
}
let phone = CGRect(x: 0, y: 0, width: 393, height: 852)
func styled(_ s: String, _ font: CTFont, _ color: CGColor) -> NSAttributedString {
  NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
}
func paginate(_ book: Manuscript, _ opt: Look, stop: () -> Bool = { false }) throws -> [Leaf] {
  var leaves = [Leaf]()
  var leaf = Leaf(caption: "正文")
  var pen = 0.0
  let font = opt.font
  let width = 393 - opt.margin * 2
  let lineHeight = opt.size * opt.pitch
  func flush() {
    if !leaf.lines.isEmpty || leaf.original != nil { leaves.append(leaf) }
    leaf = Leaf(caption: leaf.caption)
    pen = 0
  }
  for original in book.parts {
    let sections =
      original.image == nil && !original.heading
      ? readingGroups(original.text, opt.easy) : [original.text]
    for section in sections {
      var p = original
      p.text = section
      if stop() { throw CancellationError() }
      if let idx = p.image {
        flush()
        leaf.original = idx
        flush()
        continue
      }
      if p.heading {
        if leaf.lines.isEmpty && leaf.caption != "正文" && leaf.caption.count > 0
          && leaves.last?.caption != leaf.caption
        {
          leaf.lines.append(("", 0))
        }
        flush()
        leaf.caption = p.text
        let captionFont = CTFontCreateWithName("PingFangSC-Regular" as CFString, 12, nil)
        let captionLine = CTLineCreateWithAttributedString(styled(p.text, captionFont, opt.hint))
        if CTLineGetTypographicBounds(captionLine, nil, nil, nil) <= width { continue }
      }
      if !leaf.lines.isEmpty { pen += opt.size * 0.98 }
      let s = p.text as NSString
      let typesetter = CTTypesetterCreateWithAttributedString(styled(p.text, font, opt.ink))
      var pos = 0
      while pos < s.length {
        var n = CTTypesetterSuggestLineBreak(typesetter, pos, width)
        if n == 0 { n = s.rangeOfComposedCharacterSequence(at: pos).length }
        let line = s.substring(with: NSRange(location: pos, length: n)).trimmingCharacters(
          in: .whitespacesAndNewlines)
        if pen + opt.size > 654 { flush() }
        leaf.lines.append((line, pen))
        pen += lineHeight
        pos += n
      }
    }
  }
  if leaf.lines.isEmpty && leaf.caption != "正文" && leaves.last?.caption != leaf.caption {
    leaf.lines.append(("", 0))
  }
  flush()
  guard !leaves.isEmpty else { throw Failure(tr("没有可输出的正文。", "No readable content found.")) }
  return leaves
}
private let paperGrain: CGImage = {
  let w = 393
  let h = 852
  var bytes = [UInt8](repeating: 0, count: w * h * 3)
  var seed: UInt32 = 721
  for y in 0..<h {
    for x in 0..<w {
      seed = seed &* 1_664_525 &+ 1_013_904_223
      let tone =
        Int(seed >> 30) - 2 + Int((sin(Double(x + y) / 46) + cos(Double(x - y) / 71)) * 0.78)
      let k = (y * w + x) * 3
      bytes[k] = UInt8(251 + tone)
      bytes[k + 1] = UInt8(244 + tone)
      bytes[k + 2] = UInt8(239 + tone)
    }
  }
  return CGImage(
    width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: w * 3,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: 0),
    provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true,
    intent: .defaultIntent)!
}()
func draw(_ leaf: Leaf, index: Int, total: Int, in ctx: CGContext, opt: Look, source: PDFDocument?)
  throws
{
  if opt.night {
    ctx.setFillColor(CGColor(srgbRed: 0.103, green: 0.111, blue: 0.115, alpha: 1))
    ctx.fill(phone)
  } else if opt.theme == .tea {
    ctx.setFillColor(CGColor(srgbRed: 221 / 255, green: 239 / 255, blue: 219 / 255, alpha: 1))
    ctx.fill(phone)
  } else {
    ctx.draw(paperGrain, in: phone)
  }
  ctx.textMatrix = .identity
  func line(_ s: String, _ f: CTFont, _ color: CGColor, _ y: Double, right: Bool = false) {
    var l = CTLineCreateWithAttributedString(styled(s, f, color))
    let limit = 393 - 2 * opt.margin
    if CTLineGetTypographicBounds(l, nil, nil, nil) > limit + 0.1 && y < 110 {
      let ellipsis = CTLineCreateWithAttributedString(styled("…", f, color))
      l = CTLineCreateTruncatedLine(l, limit, .end, ellipsis) ?? l
    }
    let x = right ? (393 - opt.margin - CTLineGetTypographicBounds(l, nil, nil, nil)) : opt.margin
    ctx.textPosition = CGPoint(x: x, y: 852 - y)
    CTLineDraw(l, ctx)
  }
  let small = CTFontCreateWithName("PingFangSC-Regular" as CFString, 12, nil)
  line(leaf.caption, small, opt.hint, 83.5)
  if let i = leaf.original, let page = source?.page(at: i) {
    let im = try raster(page, length: 1690)
    let scale = min(355 / Double(im.width), 640 / Double(im.height))
    let w = Double(im.width) * scale
    let h = Double(im.height) * scale
    ctx.draw(im, in: CGRect(x: (393 - w) / 2, y: 404 - h / 2, width: w, height: h))
    line(tr("原书第 \(i+1) 页 · 保留原图", "Original page \(i+1)"), small, opt.hint, 814)
  }
  let f = opt.font
  for (s, offset) in leaf.lines { line(s, f, opt.ink, 126 + opt.size * 0.84 + offset) }
  line("\(index+1) / \(total)", small, opt.hint, 814, right: true)
}
func preview(_ pages: [Leaf], _ i: Int, _ opt: Look, _ doc: PDFDocument?) -> CGImage? {
  guard pages.indices.contains(i),
    let ctx = CGContext(
      data: nil, width: 786, height: 1704, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { return nil }
  ctx.scaleBy(x: 2, y: 2)
  try? draw(pages[i], index: i, total: pages.count, in: ctx, opt: opt, source: doc)
  return ctx.makeImage()
}
