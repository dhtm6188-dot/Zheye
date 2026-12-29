import AppKit
import CryptoKit
import SwiftUI

// Original print-style jackets. The same title keeps its design across editions and launches.
extension Color {
  fileprivate init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
      blue: Double(hex & 255) / 255)
  }
}
struct Jacket: View {
  let info: BookInfo
  var width: CGFloat = 161
  var chinese: Bool { info.title.range(of: "[一-龥]", options: .regularExpression) != nil }
  var seed: [UInt8] { Array(SHA256.hash(data: Data(info.title.utf8))) }
  var variant: Int {
    let primary = Int(seed[0]) % 3
    if primary == 0 { return [0, 6, 7, 3, 8, 0][Int(seed[2]) % 6] }
    return primary + (chinese ? 0 : 3)
  }
  var design: Int {
    switch Int(seed[1]) % 4 {
    case 0: return Int(seed[2]) % 2 == 0 ? 2 : 3
    case 1: return 0
    case 2: return 1
    default: return Int(seed[2]) % 2 == 0 ? 3 : 2
    }
  }
  var colors: [Color] {
    let inks: [[UInt32]] = [
      [0x16483e, 0xfff0c6, 0x86ab8c, 0x437360, 0xefac68],
      [0xf3e3c5, 0x332e26, 0xc58557, 0x973e2a, 0xbf4225],
      [0x23374b, 0xf6dda6, 0x8ea5a7, 0x4c7580, 0xf0aa68],
      [0x1f3151, 0xfff5dc, 0x94aadc, 0x3f6185, 0xffb072],
      [0x834438, 0xffe8c1, 0xe9bb83, 0xc67b60, 0xf6da99],
      [0xe6dbc1, 0x20384b, 0x5a8390, 0x354d64, 0xd86231],
      [0xcbd9ce, 0x123c37, 0x408675, 0x1f5049, 0xc65236],
      [0x4b3853, 0xffedce, 0xbc88a1, 0x83576e, 0xf4b76b],
      [0x28465b, 0xf4e5bb, 0x70a9b0, 0x456779, 0xf4c777],
    ]
    return inks[variant].map { Color(hex: $0) }
  }
  var body: some View {
    let w = width
    let h = w * 1.44
    ZStack {
      if let data = info.cover, let cover = NSImage(data: data) {
        Image(nsImage: cover).resizable().scaledToFill().frame(width: w, height: h).clipped()
      } else {
        let ink = colors
        let motif = design
        ink[0]
        Canvas { c, size in
          c.scaleBy(x: size.width / 200, y: size.height / 288)
          func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ col: Color) {
            c.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(col))
          }
          func disc(_ x: Double, _ y: Double, _ r: Double, _ col: Color) {
            c.fill(
              Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
              with: .color(col))
          }
          func stroke(_ a: CGPoint, _ b: CGPoint, _ col: Color, _ weight: CGFloat) {
            var line = Path()
            line.move(to: a)
            line.addLine(to: b)
            c.stroke(line, with: .color(col), lineWidth: weight)
          }
          rect(24, 21, 31, 1.4, ink[1].opacity(0.84))
          rect(58, 21, 3, 1.4, ink[1].opacity(0.84))
          if motif == 0 {
            disc(145, 188, 22, ink[4])
            for idx in 0..<4 {
              var ridge = Path()
              let offset = CGFloat(idx) * 24
              for x in stride(from: 0, through: 202, by: 2) {
                let xx = Double(x)
                let a = sin(xx / 32 + Double(idx) * 1.84) * 16.0
                let b = cos(xx / 14 + Double(idx) * 2.4) * 5.0
                let y = 196.0 + offset + a + b + sin(xx / 3.5) * 0.9
                if x == 0 {
                  ridge.move(to: CGPoint(x: xx, y: y))
                } else {
                  ridge.addLine(to: CGPoint(x: xx, y: y))
                }
              }
              ridge.addLine(to: CGPoint(x: 202, y: 292))
              ridge.addLine(to: CGPoint(x: 0, y: 292))
              ridge.closeSubpath()
              c.fill(
                ridge,
                with: .color([ink[2], ink[3], ink[1], ink[3]][idx].opacity(idx == 0 ? 0.78 : 1)))
              c.drawLayer { context in
                context.clip(to: ridge)
                for x in stride(from: -160, through: 200, by: 3) {
                  var path = Path()
                  path.move(to: CGPoint(x: x, y: 170))
                  path.addLine(to: CGPoint(x: x + 73, y: 300))
                  context.stroke(path, with: .color(ink[0].opacity(0.22)), lineWidth: 0.65)
                }
              }
            }
            for j in 0...2 {
              let x = 36.0 + Double(j) * 15
              let y = [163.0, 156.0, 162.0][j]
              var v = Path()
              v.move(to: CGPoint(x: x, y: y))
              v.addQuadCurve(to: CGPoint(x: x + 6, y: y + 3), control: CGPoint(x: x + 5, y: y))
              v.addQuadCurve(to: CGPoint(x: x + 13, y: y - 1), control: CGPoint(x: x + 8, y: y))
              c.stroke(v, with: .color(ink[1]), lineWidth: 1.05)
            }
          } else if motif == 2 {
            disc(130, 190, 26, ink[4])
            for j in 0..<34 {
              var wave = Path()
              for x in stride(from: 0, through: 201, by: 3) {
                let xx = Double(x)
                let t = Double(j)
                let a = sin(xx / 31 + 0.09 * t) * 14
                let b = sin(xx / 13 - t * 0.14) * 4
                let y = 202 + t * 3.15 + a + b
                if x == 0 {
                  wave.move(to: CGPoint(x: xx, y: y))
                } else {
                  wave.addLine(to: CGPoint(x: xx, y: y))
                }
              }
              c.stroke(
                wave, with: .color(j % 6 == 0 ? ink[1] : ink[2]), lineWidth: j % 6 == 0 ? 1.05 : 0.8
              )
            }
          } else if motif == 3 {
            for i in 0..<6 {
              let r = CGFloat(81 - 10 * i)
              let x = 105 - r
              var arch = Path()
              arch.move(to: CGPoint(x: x, y: 288))
              arch.addLine(to: CGPoint(x: x, y: 231))
              arch.addArc(
                center: CGPoint(x: 105, y: 231), radius: r, startAngle: .degrees(180),
                endAngle: .degrees(360), clockwise: false)
              arch.addLine(to: CGPoint(x: 105 + r, y: 288))
              c.stroke(arch, with: .color(i == 5 ? ink[1] : ink[2]), lineWidth: 1.2)
            }
            disc(105, 226, 13, ink[4])
            for i in 0..<9 {
              let y = 245.0 + Double(i) * 5
              rect(74 - Double(i) * 4, y, 62 + Double(i) * 8, 3.4, i % 2 == 0 ? ink[3] : ink[2])
            }
          } else {
            let center = CGPoint(x: 143, y: 265)
            for i in 0..<18 {
              let r = CGFloat(20 + i * 6)
              c.stroke(
                Path(
                  ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                with: .color(ink[2].opacity(0.9)), lineWidth: 0.72)
            }
            for j in 0..<9 {
              let p = CGPoint(x: 24 + 21 * j, y: 188 + ((j * 49) % 88))
              stroke(center, p, ink[1].opacity(0.8), 0.65)
              disc(p.x, p.y, 2.1, ink[1])
            }
            disc(143, 265, 18, ink[4])
            disc(56, 207, 6, ink[4])
            disc(159, 172, 5, ink[1])
          }
          var random: UInt32 = 41
          for _ in 0..<960 {
            random = random &* 1_664_525 &+ 1_013_904_223
            let px = Double(random % 2000) / 10
            random = random &* 1_664_525 &+ 1_013_904_223
            let py = Double(random % 2880) / 10
            rect(px, py, 0.68, 0.48, ink[1].opacity(0.13))
          }
        }
        VStack(alignment: .leading, spacing: w * 0.048) {
          Text(info.title).font(
            chinese
              ? .custom("STSongti-SC-Bold", size: w * (info.title.count <= 6 ? 0.132 : 0.119))
              : .system(size: w * 0.106, weight: .semibold, design: .serif)
          )
          .lineLimit(chinese ? 3 : 4).minimumScaleFactor(0.56).lineSpacing(w * 0.009)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, alignment: .leading)
          if !info.subtitle.isEmpty {
            Text(info.subtitle).font(.custom("STSongti-SC-Regular", size: w * 0.063)).lineLimit(2)
              .minimumScaleFactor(0.7)
          }
          if !info.author.isEmpty {
            Text(info.author).font(.system(size: w * 0.046, weight: .medium, design: .serif))
              .lineLimit(2).minimumScaleFactor(0.78).opacity(0.87)
          }
        }.foregroundStyle(ink[1]).frame(width: w * 0.775, height: w * 0.57, alignment: .topLeading)
          .offset(x: w * 0.014, y: -w * 0.269)
      }
      LinearGradient(
        stops: [
          .init(color: .black.opacity(0.17), location: 0),
          .init(color: .white.opacity(0.13), location: 0.017),
          .init(color: .black.opacity(0.14), location: 0.041),
          .init(color: .white.opacity(0.09), location: 0.054),
          .init(color: .clear, location: 0.084), .init(color: .clear, location: 0.976),
          .init(color: .black.opacity(0.065), location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }.frame(width: w, height: h).clipShape(RoundedRectangle(cornerRadius: max(2, w * 0.025)))
      .overlay(
        RoundedRectangle(cornerRadius: max(2, w * 0.025)).stroke(
          .black.opacity(0.08), lineWidth: 0.7)
      )
      .shadow(color: .black.opacity(0.10), radius: w * 0.033, x: 1, y: w * 0.028).shadow(
        color: .black.opacity(0.05), radius: 1, y: 1)
  }
}
