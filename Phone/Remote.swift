import Foundation
import LocalAuthentication
import SwiftUI
import UIKit

enum Tool: String, CaseIterable, Identifiable {
  case pad = "Pad"
  case keys = "Keys"
  case media = "Media"
  var id: String { rawValue }
  var symbol: String {
    switch self {
    case .pad: return "rectangle.and.hand.point.up.left"
    case .keys: return "keyboard"
    case .media: return "music.note"
    }
  }
}

@Observable final class Remote {
  var macs: [Ticket] = []
  var connecting: String?
  var pairingCode: String?
  var mode: Mode?
  var selected: Ticket?
  var tool = Tool.pad
  var practice = Practice()
  var picture: UIImage?
  var alert: String?
  var banner: String?
  var changing = false
  private var link: Link?
  private var authenticator: LAContext?
  private var pending: Mode?
  private var dragging = false
  private var request = UUID()

  var isDemo: Bool { selected == nil && mode != nil }
  var title: String { selected?.name ?? "Practice Mac" }

  init() {
    do { macs = try Vault.load() } catch {
      alert = "Couldn’t open the saved Macs in Keychain. Unlock the phone and reopen the app."
    }
    #if DEBUG
      let args = ProcessInfo.processInfo.arguments
      if args.contains("-demoDesktop") { demo(.desktop) }
      if args.contains("-demoRemote") { demo(.remote) }
      if args.contains("-demoKeys") { tool = .keys }
      if args.contains("-demoMedia") { tool = .media }
    #endif
  }

  func demo(_ start: Mode) {
    end()
    practice = Practice()
    mode = start
  }

  func connect(_ ticket: Ticket, start: Mode) {
    end()
    connecting = "Unlock to connect"
    let auth = LAContext()
    authenticator = auth
    let token = request
    auth.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Connect to " + ticket.name) {
      [weak self] ok, _ in
      DispatchQueue.main.async {
        guard let self, self.request == token else { return }
        self.authenticator = nil
        guard ok else {
          self.end()
          self.alert = "Authentication cancelled or unavailable. Set a device passcode to connect."
          return
        }
        self.open(ticket, mode: start)
      }
    }
  }

  func pair(_ code: String) {
    guard let ticket = try? Ticket.read(code) else {
      alert = "That code isn’t a Duo Host invitation. Make a new code on your Mac and try again."
      return
    }
    end()
    open(ticket, mode: nil)
  }

  private func open(_ ticket: Ticket, mode initial: Mode?) {
    connecting = "Connecting to " + ticket.name
    selected = ticket
    do {
      let channel = try Link(ticket: ticket)
      link = channel
      channel.ready = { [weak self, weak channel] in
        guard let self, let channel, self.link === channel else { return }
        if let initial {
          self.change(to: initial)
        } else {
          let code = String(Int.random(in: 1000...9999))
          self.pairingCode = code
          self.connecting = "Confirm this number on " + ticket.name
          channel.send(.enroll(code))
        }
      }
      channel.ended = { [weak self, weak channel] in
        guard let self, let channel, self.link === channel else { return }
        self.end()
        self.alert =
          "Connection ended. Check that Duo Host is sharing on the saved address and both devices are on the same Wi-Fi or Tailscale network."
      }
      channel.receive = { [weak self, weak channel] payload in
        guard let self, let channel, self.link === channel else { return }
        switch payload {
        case .packet(.approved(let saved)):
          guard initial == nil, self.pairingCode != nil, saved.isValid, saved.id == ticket.id,
            saved.name == ticket.name, saved.address == ticket.address, saved.key != ticket.key
          else {
            channel.close()
            return
          }
          var list = self.macs.filter { $0.id != saved.id }
          list.insert(saved, at: 0)
          guard self.save(list) else {
            self.end()
            return
          }
          self.pairingCode = nil
          channel.send(.saved) { [weak self, weak channel] in
            guard let self, let channel, self.link === channel else { return }
            self.end()
            self.banner = saved.name + " paired"
          }
        case .packet(.active(let active)):
          guard initial != nil, self.pending == active else {
            channel.close()
            return
          }
          self.mode = active
          self.pending = nil
          self.connecting = nil
          self.changing = false
          if !active.video { self.picture = nil }
        case .jpeg(let data):
          guard self.mode?.video == true else { return }
          guard let image = UIImage(data: data), image.size.width <= 4096, image.size.height <= 4096
          else {
            channel.close()
            return
          }
          self.picture = image
        case .packet(.error(let reason)):
          self.end()
          self.alert = String(reason.prefix(240))
        default: channel.close()
        }
      }
      channel.start()
    } catch {
      end()
      alert = "Check the Mac address and try again."
    }
  }

  func change(to target: Mode) {
    guard !changing else { return }
    releaseDrag()
    if isDemo {
      mode = target
      return
    }
    guard let link else { return }
    pending = target
    changing = true
    link.send(.start(target))
  }

  func input(_ action: Input) {
    guard mode?.control == true, !changing, action.valid else { return }
    if case .drag(let down) = action {
      guard dragging != down else { return }
      dragging = down
    }
    if isDemo { practice.input(action) } else { link?.send(.input(action)) }
  }

  func releaseDrag() {
    if dragging { input(.drag(false)) }
  }

  func end() {
    dragging = false
    request = UUID()
    authenticator?.invalidate()
    authenticator = nil
    link?.ended = {}
    link?.close()
    link = nil
    connecting = nil
    pairingCode = nil
    mode = nil
    selected = nil
    picture = nil
    tool = .pad
    changing = false
    pending = nil
    banner = nil
  }

  @discardableResult func save(_ list: [Ticket]) -> Bool {
    do {
      try Vault.store(list)
      macs = list
      return true
    } catch {
      alert = "Couldn’t update Keychain. Check the pairing on your Mac and try again."
      return false
    }
  }
}

@Observable final class Practice {
  var cursor = CGPoint(x: 0.61, y: 0.45)
  var names = ["Valley", "Sunrise", "Dusk", "Ridge", "Haze", "Pines"]
  var selected = 1
  var playing = true
  var volume = 6
  var track = 0
  var dragging = false
  var feedback = "Try a gesture"
  var lastClick = 0
  var song: String { ["Sunroom", "Daybreak", "Blue hour"][track] }
  func input(_ action: Input) {
    switch action {
    case .move(let x, let y):
      cursor = CGPoint(x: min(max(cursor.x + x / 620, 0), 1), y: min(max(cursor.y + y / 390, 0), 1))
      feedback = dragging ? "Dragging" : "Pointer moved"
    case .point(let x, let y):
      cursor = CGPoint(x: x, y: y)
      select()
    case .click(let right):
      if right {
        feedback = "Right click"
        lastClick += 1
      } else {
        select()
      }
    case .scroll(_, let y):
      feedback = y > 0 ? "Scroll down" : "Scroll up"
      selected = (selected + 3) % 6
    case .drag(let down):
      dragging = down
      feedback = down ? "Dragging" : "Dropped"
    case .type(let text, let mods):
      if mods.isEmpty || mods == [.shift] {
        if names[selected].count < 16 {
          names[selected] += mods.contains(.shift) ? text.uppercased() : text
        }
        feedback = names[selected]
      } else {
        feedback = mods.map(\.rawValue).sorted().joined(separator: " + ") + " + " + text
      }
    case .special(let key, _):
      switch key {
      case .delete: if !names[selected].isEmpty { names[selected].removeLast() }
      case .space: if names[selected].count < 16 { names[selected] += " " }
      case .left: selected = (selected + 5) % 6
      case .right, .tab: selected = (selected + 1) % 6
      case .up, .down: selected = (selected + 3) % 6
      default: break
      }
      feedback = key.rawValue.capitalized
    case .media(let key):
      switch key {
      case .playPause: playing.toggle()
      case .next: track = (track + 1) % 3
      case .previous: track = (track + 2) % 3
      case .louder: volume = min(volume + 1, 10)
      case .quieter: volume = max(volume - 1, 0)
      case .mute: volume = volume == 0 ? 6 : 0
      }
      feedback = song
    }
  }
  func select() {
    lastClick += 1
    if (0.29...0.9).contains(cursor.x), (0.27...0.79).contains(cursor.y) {
      selected = (cursor.y > 0.533 ? 3 : 0) + min(2, Int((cursor.x - 0.29) / 0.2))
      feedback = names[selected]
    } else {
      feedback = "Click"
    }
  }
}
