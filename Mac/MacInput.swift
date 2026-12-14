import AppKit
import ApplicationServices

// Input is delivered only after the host accepts the requested mode.
final class MacInput {
  private var held = false
  private var cursor: CGPoint { CGEvent(source: nil)?.location ?? .zero }
  private var lastTap = Date.distantPast
  private var lastPosition = CGPoint.zero
  private static let special: [SpecialKey: CGKeyCode] = [
    .escape: 53, .tab: 48, .delete: 51, .enter: 36, .space: 49,
    .left: 123, .right: 124, .up: 126, .down: 125,
  ]
  private static let physical: [String: CGKeyCode] = Dictionary(
    uniqueKeysWithValues:
      zip(
        Array("asdfhgzxcv§bqweryt123465=97-80]ou[ip").map(String.init), (0...35).map(CGKeyCode.init)
      )
  ).merging([
    "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45, "m": 46,
    ".": 47,
  ]) { a, _ in a }

  func perform(_ action: Input) {
    switch action {
    case .move(let dx, let dy):
      let p = cursor
      let rect = CGDisplayBounds(CGMainDisplayID())
      mouse(
        held ? .leftMouseDragged : .mouseMoved,
        at: CGPoint(
          x: min(max(p.x + dx, rect.minX), rect.maxX - 1),
          y: min(max(p.y + dy, rect.minY), rect.maxY - 1)))
    case .point(let x, let y):
      let rect = CGDisplayBounds(CGMainDisplayID())
      click(
        at: CGPoint(x: rect.minX + x * (rect.width - 1), y: rect.minY + y * (rect.height - 1)),
        right: false)
    case .click(let right): click(at: cursor, right: right)
    case .scroll(let x, let y):
      CGEvent(
        scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(y),
        wheel2: Int32(x), wheel3: 0)?.post(tap: .cghidEventTap)
    case .drag(let down):
      held = down
      mouse(down ? .leftMouseDown : .leftMouseUp, at: cursor)
    case .special(let key, let mods):
      if let code = Self.special[key] { keyboard(code, nil, mods) }
    case .type(let text, let mods):
      if mods.isEmpty {
        keyboard(0, text, [])
      } else if let code = Self.physical[text.lowercased()] {
        keyboard(code, nil, mods)
      }
    case .media(let media):
      let codes: [MediaKey: Int] = [
        .louder: 0, .quieter: 1, .mute: 7, .playPause: 16, .next: 17, .previous: 18,
      ]
      guard let code = codes[media] else { return }
      for state in [0xA00, 0xB00] {
        NSEvent.otherEvent(
          with: .systemDefined, location: .zero,
          modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state)),
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
          subtype: 8, data1: code << 16 | state, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
      }
    }
  }

  private func click(at p: CGPoint, right: Bool) {
    let double =
      !right && Date().timeIntervalSince(lastTap) < NSEvent.doubleClickInterval
      && hypot(p.x - lastPosition.x, p.y - lastPosition.y) < 5
    let count = Int64(double ? 2 : 1)
    lastTap = right || double ? .distantPast : Date()
    lastPosition = p
    mouse(right ? .rightMouseDown : .leftMouseDown, at: p, right: right, count: count)
    mouse(right ? .rightMouseUp : .leftMouseUp, at: p, right: right, count: count)
  }

  private func mouse(_ type: CGEventType, at p: CGPoint, right: Bool = false, count: Int64 = 1) {
    let event = CGEvent(
      mouseEventSource: nil, mouseType: type, mouseCursorPosition: p,
      mouseButton: right ? .right : .left)
    event?.setIntegerValueField(.mouseEventClickState, value: count)
    event?.post(tap: .cghidEventTap)
  }

  private func keyboard(_ code: CGKeyCode, _ text: String?, _ mods: Set<Modifier>) {
    var flags = CGEventFlags()
    if mods.contains(.command) { flags.insert(.maskCommand) }
    if mods.contains(.option) { flags.insert(.maskAlternate) }
    if mods.contains(.control) { flags.insert(.maskControl) }
    if mods.contains(.shift) { flags.insert(.maskShift) }
    for down in [true, false] {
      guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else {
        continue
      }
      event.flags = flags
      if let text {
        let bytes = Array(text.utf16)
        event.keyboardSetUnicodeString(stringLength: bytes.count, unicodeString: bytes)
      }
      event.post(tap: .cghidEventTap)
    }
  }
}
