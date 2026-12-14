import SwiftUI

extension Color {
  static let pine = Color(red: 0.055, green: 0.126, blue: 0.111)
  static let card = Color(red: 0.124, green: 0.213, blue: 0.188)
  static let raised = Color(red: 0.175, green: 0.273, blue: 0.242)
  static let lime = Color(red: 0.839, green: 0.978, blue: 0.475)
  static let mist = Color(red: 0.736, green: 0.804, blue: 0.77)
}

struct Pill: ButtonStyle {
  var selected = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.headline)
      .foregroundStyle(selected ? Color.pine : .white)
      .padding(.horizontal, 13).frame(minHeight: 48)
      .background(selected ? Color.lime : Color.raised, in: Capsule())
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}

struct Landscape: View {
  var index = 0
  var body: some View {
    Canvas { context, size in
      let palettes: [[Color]] = [
        [
          .init(red: 0.94, green: 0.50, blue: 0.40), .init(red: 1, green: 0.86, blue: 0.62),
          .init(red: 0.90, green: 0.49, blue: 0.34), .init(red: 0.61, green: 0.32, blue: 0.35),
          .init(red: 0.36, green: 0.23, blue: 0.34), .init(red: 0.13, green: 0.17, blue: 0.24),
        ],
        [
          .mint, .init(red: 0.96, green: 0.94, blue: 0.68),
          .init(red: 0.47, green: 0.72, blue: 0.64), .init(red: 0.27, green: 0.52, blue: 0.51),
          .init(red: 0.15, green: 0.32, blue: 0.36), .pine,
        ],
        [
          .indigo, .init(red: 0.99, green: 0.7, blue: 0.7),
          .init(red: 0.68, green: 0.49, blue: 0.69), .init(red: 0.52, green: 0.34, blue: 0.55),
          .init(red: 0.35, green: 0.27, blue: 0.46), .init(red: 0.17, green: 0.15, blue: 0.33),
        ],
      ]
      let palette = palettes[index % 3]
      let w = size.width
      let h = size.height
      context.fill(
        Path(CGRect(origin: .zero, size: size)),
        with: .linearGradient(
          Gradient(colors: Array(palette.prefix(2))), startPoint: .zero,
          endPoint: CGPoint(x: w * 0.4, y: h * 0.68)))
      context.fill(
        Path(ellipseIn: CGRect(x: w * 0.64, y: h * 0.15, width: h * 0.25, height: h * 0.25)),
        with: .color(Color(red: 1, green: 0.94, blue: 0.72)))
      for i in 0..<4 {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: h))
        for j in 0...90 {
          let t = Double(j) / 90
          let wave = 0.095 * sin(t * 11 + Double(i) * 2) + 0.053 * cos(t * 18 - Double(i))
          p.addLine(to: CGPoint(x: w * t, y: h * (0.42 + 0.13 * Double(i) + wave)))
        }
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        context.fill(p, with: .color(palette[i + 2]))
      }
    }.accessibilityHidden(true)
  }
}

struct Laptop: View {
  var index: Int
  var body: some View {
    VStack(spacing: 0) {
      Landscape(index: index).frame(width: 78, height: 49).clipShape(.rect(cornerRadius: 4))
        .padding(3).background(.black, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.gray, lineWidth: 1))
      Capsule().fill(
        .linearGradient(colors: [.gray, .white, .gray], startPoint: .leading, endPoint: .trailing)
      ).frame(width: 96, height: 4)
    }.accessibilityHidden(true)
  }
}
