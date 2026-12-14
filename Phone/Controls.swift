import SwiftUI
import UIKit

struct Controls: View {
  @Bindable var remote: Remote
  var tall: Bool
  @State private var modifiers = Set<Modifier>()
  @State private var numeric = false

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 2) {
        ForEach(Tool.allCases) { tool in
          let current = remote.tool == tool
          Button {
            remote.tool = tool
          } label: {
            Label(tool.rawValue, systemImage: tool.symbol).font(.headline)
              .lineLimit(1).minimumScaleFactor(0.7)
              .frame(maxWidth: .infinity, minHeight: 46)
              .foregroundStyle(current ? Color.pine : .white)
              .background(current ? Color.lime : .clear, in: Capsule())
          }.accessibilityAddTraits(current ? .isSelected : [])
        }
      }.padding(5).background(Color.card, in: Capsule())
      if remote.isDemo && remote.mode == .remote {
        Text(remote.practice.feedback).foregroundStyle(Color.mist).font(.subheadline).lineLimit(1)
          .accessibilityLabel("Practice input. " + remote.practice.feedback)
      }
      switch remote.tool {
      case .pad: pad
      case .keys:
        if tall {
          keyboard.frame(height: 273)
          pad
        } else {
          keyboard
        }
      case .media: media
      }
    }
    .onChange(of: remote.tool) { _, _ in modifiers.removeAll() }
    .sensoryFeedback(.selection, trigger: remote.tool)
  }

  private var pad: some View {
    VStack(spacing: 0) {
      PadSurface(send: remote.input)
        .background {
          Canvas { context, size in
            for i in stride(from: 15.0, to: size.width - 10, by: 17) {
              for j in stride(from: 15.0, to: size.height - 10, by: 17) {
                context.fill(
                  Path(ellipseIn: CGRect(x: i, y: j, width: 2.3, height: 2.3)),
                  with: .color(.mist.opacity(0.25)))
              }
            }
          }
        }
        .accessibilityElement()
        .accessibilityLabel("Trackpad")
        .accessibilityHint("Move one finger to point, two to scroll. Hold to drag.")
      Divider()
      HStack(spacing: 0) {
        Button {
          remote.input(.click(right: false))
        } label: {
          Text("Click").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        Divider()
        Button {
          remote.input(.click(right: true))
        } label: {
          Text("Right click").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }.font(.headline).foregroundStyle(.white).frame(height: 54)
    }
    .background(Color.card, in: .rect(cornerRadius: 24))
    .clipShape(.rect(cornerRadius: 24))
    .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.mist.opacity(0.24)))
  }

  private var keyboard: some View {
    let upper = modifiers.contains(.shift)
    let rows =
      numeric ? ["1234567890", "-/:;()$&@", ".,?!'#+"] : ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    return VStack(spacing: 6) {
      HStack(spacing: 5) {
        key("esc") { special(.escape) }
        key("tab") { special(.tab) }
        modifier(.control, "control")
        modifier(.option, "option")
        modifier(.command, "command")
        key("", "arrow.up") { special(.up) }
        key("", "arrow.down") { special(.down) }
      }
      ForEach(0..<3, id: \.self) { i in
        HStack(spacing: 4) {
          if i == 2 { modifier(.shift, "shift") }
          ForEach(Array(rows[i]), id: \.self) { c in
            let text = upper ? String(c).uppercased() : String(c)
            key(text) {
              remote.input(.type(text, modifiers))
              modifiers.removeAll()
            }
          }
          if i == 2 { key("", "delete.left") { special(.delete) } }
        }.padding(.horizontal, i == 1 ? 12 : 0)
      }
      HStack(spacing: 5) {
        key(numeric ? "ABC" : "123") { numeric.toggle() }
        key("", "arrow.left") { special(.left) }
        key("space") { special(.space) }.layoutPriority(1).frame(minWidth: 87)
        key("", "arrow.right") { special(.right) }
        key("", "return") { special(.enter) }
      }
    }
  }

  private func special(_ value: SpecialKey) {
    remote.input(.special(value, modifiers))
    modifiers.removeAll()
  }

  private func modifier(_ value: Modifier, _ symbol: String) -> some View {
    key("", symbol, active: modifiers.contains(value)) {
      if modifiers.contains(value) { modifiers.remove(value) } else { modifiers.insert(value) }
    }.accessibilityLabel(value.rawValue)
  }
  private func key(
    _ name: String, _ symbol: String? = nil, active: Bool = false, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Group {
        if let symbol {
          Image(systemName: symbol)
        } else {
          Text(name).lineLimit(1).minimumScaleFactor(0.62)
        }
      }.font(.system(size: name.count > 1 ? 16 : 19, weight: .medium)).frame(
        maxWidth: .infinity, maxHeight: .infinity
      )
      .foregroundStyle(active ? Color.pine : .white)
      .background(active ? Color.lime : Color.raised, in: .rect(cornerRadius: 9))
    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
  }

  private var media: some View {
    VStack(spacing: 12) {
      Spacer(minLength: 0)
      Text(remote.isDemo ? remote.practice.song : "Playback on " + remote.title).font(.headline)
        .lineLimit(1)
      HStack(spacing: 25) {
        mediaButton(.previous, "backward.end.fill", "Previous track")
        mediaButton(
          .playPause,
          remote.isDemo ? (remote.practice.playing ? "pause.fill" : "play.fill") : "playpause.fill",
          "Play or pause", primary: true)
        mediaButton(.next, "forward.end.fill", "Next track")
      }
      Divider().padding(.horizontal)
      HStack(spacing: 20) {
        mediaButton(.quieter, "speaker.minus.fill", "Volume down")
        if remote.isDemo {
          ProgressView(value: Double(remote.practice.volume), total: 10).frame(maxWidth: 120)
        }
        mediaButton(.mute, "speaker.slash.fill", "Mute or restore")
        mediaButton(.louder, "speaker.plus.fill", "Volume up")
      }
      Spacer(minLength: 0)
    }.padding(12).frame(maxWidth: .infinity).background(Color.card, in: .rect(cornerRadius: 24))
  }

  private func mediaButton(
    _ action: MediaKey, _ symbol: String, _ name: String, primary: Bool = false
  ) -> some View {
    Button {
      remote.input(.media(action))
    } label: {
      Image(systemName: symbol).font(.title2).frame(
        width: primary ? 68 : 49, height: primary ? 68 : 49
      )
      .foregroundStyle(primary ? Color.pine : .white).background(
        primary ? Color.lime : .raised, in: Circle())
    }.accessibilityLabel(name)
  }
}

struct PadSurface: UIViewRepresentable {
  let send: (Input) -> Void
  func makeCoordinator() -> Coordinator { Coordinator(send) }
  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    let c = context.coordinator
    let hold = UILongPressGestureRecognizer(target: c, action: #selector(c.hold))
    hold.minimumPressDuration = 0.34
    let tap = UITapGestureRecognizer(target: c, action: #selector(c.tap))
    let right = UITapGestureRecognizer(target: c, action: #selector(c.tap))
    right.numberOfTouchesRequired = 2
    let pan = UIPanGestureRecognizer(target: c, action: #selector(c.pan))
    pan.maximumNumberOfTouches = 1
    let scroll = UIPanGestureRecognizer(target: c, action: #selector(c.pan))
    scroll.minimumNumberOfTouches = 2
    scroll.maximumNumberOfTouches = 2
    for gesture in [hold, tap, right, pan, scroll] { view.addGestureRecognizer(gesture) }
    return view
  }
  func updateUIView(_ view: UIView, context: Context) {}
  static func dismantleUIView(_ view: UIView, coordinator: Coordinator) { coordinator.release() }

  final class Coordinator: NSObject {
    let send: (Input) -> Void
    var last: CGPoint?
    init(_ send: @escaping (Input) -> Void) { self.send = send }
    @objc func tap(_ tap: UITapGestureRecognizer) {
      send(.click(right: tap.numberOfTouchesRequired == 2))
    }
    @objc func pan(_ pan: UIPanGestureRecognizer) {
      guard pan.state == .changed || pan.state == .began else { return }
      let delta = pan.translation(in: pan.view)
      pan.setTranslation(.zero, in: pan.view)
      if pan.minimumNumberOfTouches == 2 {
        send(.scroll(delta.x * 2, delta.y * 2))
      } else {
        send(.move(delta.x * 1.55, delta.y * 1.55))
      }
    }
    @objc func hold(_ hold: UILongPressGestureRecognizer) {
      let p = hold.location(in: hold.view)
      switch hold.state {
      case .began:
        last = p
        send(.drag(true))
      case .changed:
        if let last { send(.move((p.x - last.x) * 1.55, (p.y - last.y) * 1.55)) }
        last = p
      default: release()
      }
    }
    func release() {
      if last != nil {
        last = nil
        send(.drag(false))
      }
    }
  }
}
