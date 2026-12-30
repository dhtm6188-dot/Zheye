import SwiftUI

enum Ink {
  // sRGB values sampled from the supplied reference after accounting for its display profile.
  static let accent = Color(.sRGB, red: 156 / 255, green: 29 / 255, blue: 46 / 255)
  static let lettering = accent
  static let pressed = Color(.sRGB, red: 126 / 255, green: 22 / 255, blue: 37 / 255)
  static let muted = Color(.sRGB, red: 108 / 255, green: 108 / 255, blue: 116 / 255)
  static let rose = Color(.sRGB, red: 247 / 255, green: 236 / 255, blue: 238 / 255)
  static let wash = Color(.sRGB, red: 253 / 255, green: 249 / 255, blue: 250 / 255)
  static let stage = Color(.sRGB, red: 245 / 255, green: 243 / 255, blue: 244 / 255)
  static let canvas = Color.white
  static let word = Color(.sRGB, red: 38 / 255, green: 38 / 255, blue: 40 / 255)
  static let gold = Color(.sRGB, red: 181 / 255, green: 138 / 255, blue: 63 / 255)
  static let paleGold = Color(.sRGB, red: 223 / 255, green: 186 / 255, blue: 116 / 255)
}

// Serif wordmark and small gilt ornaments sit outside book art and EPUB content.
private struct GiltStar: Shape {
  func path(in r: CGRect) -> Path {
    var p = Path()
    let w = r.width
    let h = r.height
    p.move(to: CGPoint(x: r.midX, y: r.minY))
    p.addCurve(
      to: CGPoint(x: r.maxX, y: r.midY),
      control1: CGPoint(x: r.midX + w * 0.08, y: r.midY - h * 0.12),
      control2: CGPoint(x: r.midX + w * 0.12, y: r.midY - h * 0.08))
    p.addCurve(
      to: CGPoint(x: r.midX, y: r.maxY),
      control1: CGPoint(x: r.midX + w * 0.12, y: r.midY + h * 0.08),
      control2: CGPoint(x: r.midX + w * 0.08, y: r.midY + h * 0.12))
    p.addCurve(
      to: CGPoint(x: r.minX, y: r.midY),
      control1: CGPoint(x: r.midX - w * 0.08, y: r.midY + h * 0.12),
      control2: CGPoint(x: r.midX - w * 0.12, y: r.midY + h * 0.08))
    p.addCurve(
      to: CGPoint(x: r.midX, y: r.minY),
      control1: CGPoint(x: r.midX - w * 0.12, y: r.midY - h * 0.08),
      control2: CGPoint(x: r.midX - w * 0.08, y: r.midY - h * 0.12))
    p.closeSubpath()
    return p
  }
}

struct Wordmark: View {
  var body: some View {
    HStack(spacing: 9) {
      ZStack(alignment: .topLeading) {
        Canvas { c, _ in
          for i in 0...1 {
            var g = c
            if i == 1 {
              g.translateBy(x: 39, y: 0)
              g.scaleBy(x: -1, y: 1)
            }
            var page = Path()
            page.move(to: CGPoint(x: 3, y: 11))
            page.addQuadCurve(to: CGPoint(x: 18.5, y: 15), control: CGPoint(x: 12, y: 10))
            page.addLine(to: CGPoint(x: 18.5, y: 32))
            page.addQuadCurve(to: CGPoint(x: 3, y: 28), control: CGPoint(x: 12, y: 27))
            page.closeSubpath()
            g.fill(page, with: .color(i == 0 ? Ink.accent : Ink.pressed))
            var edge = Path()
            edge.move(to: CGPoint(x: 0.75, y: 15))
            edge.addLine(to: CGPoint(x: 0.75, y: 30.5))
            edge.addQuadCurve(to: CGPoint(x: 17.5, y: 34), control: CGPoint(x: 11, y: 29.5))
            g.stroke(
              edge, with: .color(Ink.accent),
              style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
          }
        }.frame(width: 39, height: 36)
        GiltStar().fill(
          LinearGradient(
            colors: [Ink.paleGold, Ink.gold], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .frame(width: 14, height: 16).offset(x: 19, y: -2)
        GiltStar().fill(Ink.gold).frame(width: 5, height: 6).offset(x: 33, y: 0)
      }.frame(width: 39, height: 36).accessibilityHidden(true)
      Text(tr("折页", "Zheye")).font(
        Language.english
          ? .system(size: 24, weight: .bold, design: .serif)
          : .custom("STSongti-SC-Black", fixedSize: 25)
      ).tracking(Language.english ? 0.2 : 1.8)
        .foregroundStyle(Ink.word).fixedSize().offset(y: 1)
    }.accessibilityElement(children: .combine)
  }
}
struct GiltRule: View {
  var body: some View {
    ZStack(alignment: .leading) {
      LinearGradient(
        colors: [Ink.gold, Ink.paleGold.opacity(0.05)], startPoint: .leading, endPoint: .trailing
      )
      .frame(width: 51, height: 1).padding(.leading, 4)
      GiltStar().fill(Ink.gold).frame(width: 9, height: 10)
    }.accessibilityHidden(true)
  }
}

struct InkLink: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.foregroundStyle(Ink.lettering)
      .opacity(!enabled ? 0.4 : (configuration.isPressed ? 0.6 : 1))
      .contentShape(Rectangle())
  }
}
struct InkPrimary: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 14, weight: .medium))
      .padding(.horizontal, 18).frame(minHeight: 34)
      .foregroundStyle(.white)
      .background(
        configuration.isPressed ? Ink.pressed : Ink.accent, in: RoundedRectangle(cornerRadius: 8)
      )
      .opacity(enabled ? 1 : 0.5)
  }
}
struct InkCheck: ToggleStyle {
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: 6) {
        RoundedRectangle(cornerRadius: 4).fill(configuration.isOn ? Ink.accent : .white)
          .overlay(
            RoundedRectangle(cornerRadius: 4).stroke(
              configuration.isOn ? Color.clear : Ink.muted.opacity(0.45), lineWidth: 1)
          )
          .overlay {
            if configuration.isOn {
              Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(
                .white)
            }
          }
          .frame(width: 14, height: 14)
        configuration.label
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).opacity(enabled ? 1 : 0.5)
      .accessibilityValue(configuration.isOn ? tr("已选中", "Selected") : tr("未选中", "Not selected"))
  }
}

struct BookActionStyle: ButtonStyle {
  enum Kind { case neutral, edit, danger, primary }
  let width: CGFloat
  var kind: Kind = .neutral
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    let primary = kind == .primary
    let background: Color = primary ? Ink.accent : (kind == .edit ? Ink.rose : Color.white)
    return configuration.label
      .font(.system(size: 13, weight: .medium)).lineLimit(1)
      .foregroundStyle(primary ? .white : (kind == .neutral ? Ink.word : Ink.accent))
      .frame(width: width, height: 38)
      .background(background, in: RoundedRectangle(cornerRadius: 9))
      .overlay {
        RoundedRectangle(cornerRadius: 9).strokeBorder(
          primary || kind == .edit
            ? Color.clear : (kind == .danger ? Ink.accent.opacity(0.22) : .black.opacity(0.14)))
      }
      .contentShape(Rectangle())
      .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.65 : 1)
  }
}
