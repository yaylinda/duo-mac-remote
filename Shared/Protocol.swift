import CryptoKit
import Foundation
import Network

enum RemoteError: Error { case invalid, oversized, closed, storage }

struct Ticket: Codable, Equatable, Identifiable {
  let id: UUID
  var name: String
  var address: String
  let key: Data
  static let port: UInt16 = 58_426

  init(id: UUID = UUID(), name: String, address: String) {
    self.id = id
    self.name = String(name.prefix(48))
    self.address = address
    self.key = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
  }

  // Only the temporary ticket is encoded as a QR code. The saved key is
  // generated separately after the owner approves the new phone.
  var invitation: String {
    guard let data = try? JSONEncoder().encode(self) else { return "" }
    return "duo1:" + data.base64EncodedString()
  }

  static func read(_ string: String) throws -> Self {
    let text = string.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.utf8.count < 2048, text.hasPrefix("duo1:"),
      let data = Data(base64Encoded: String(text.dropFirst(5))),
      let item = try? JSONDecoder().decode(Self.self, from: data),
      item.isValid
    else { throw RemoteError.invalid }
    return item
  }

  var isValid: Bool {
    key.count == 32 && !name.isEmpty && name.count <= 48
      && !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
      && Self.isPrivate(address)
  }

  static func isPrivate(_ address: String) -> Bool {
    guard let ip = IPv4Address(address) else { return false }
    let b = Array(ip.rawValue)
    guard b.map(String.init).joined(separator: ".") == address else { return false }
    return address == "127.0.0.1" || b[0] == 10 || (b[0] == 172 && (16...31).contains(b[1]))
      || (b[0] == 192 && b[1] == 168) || (b[0] == 100 && (64...127).contains(b[1]))
  }
}

enum Mode: String, Codable, CaseIterable {
  case view, desktop, remote
  var video: Bool { self != .remote }
  var control: Bool { self != .view }
}

enum MediaKey: String, Codable { case previous, playPause, next, quieter, louder, mute }
enum SpecialKey: String, Codable {
  case escape, tab, delete, enter, left, right, up, down, space
}
enum Modifier: String, Codable, Hashable { case command, shift, option, control }

enum Input: Codable, Equatable {
  case move(Double, Double)
  case point(Double, Double)
  case click(right: Bool)
  case scroll(Double, Double)
  case drag(Bool)
  case type(String, Set<Modifier>)
  case special(SpecialKey, Set<Modifier>)
  case media(MediaKey)

  var valid: Bool {
    switch self {
    case .move(let x, let y), .scroll(let x, let y):
      return abs(x) <= 2000 && abs(y) <= 2000
    case .point(let x, let y):
      return (0...1).contains(x) && (0...1).contains(y)
    case .type(let text, _):
      return text.count == 1 && text.utf8.count <= 16
        && !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    default: return true
    }
  }
}

enum Packet: Codable, Equatable {
  case enroll(String)
  case approved(Ticket)
  case saved
  case start(Mode)
  case active(Mode)
  case input(Input)
  case error(String)
  case ping
  case pong
}

// The host decides what can run. A request to enable input must be explicit.
// No event is carried from one connection into another.
struct Access {
  private(set) var mode: Mode?
  private(set) var dragging = false

  mutating func change(to requested: Mode?, release: () -> Void) {
    if dragging { release() }
    dragging = false
    mode = requested
  }

  mutating func accepts(_ action: Input) -> Bool {
    guard mode?.control == true, action.valid else { return false }
    switch action {
    case .drag(let down):
      guard dragging != down else { return false }
      dragging = down
    case .point, .click:
      if dragging { return false }
    default: break
    }
    return true
  }
}

enum Wire {
  static let maxControl = 4096
  static let maxImage = 2_000_000

  enum Payload {
    case packet(Packet)
    case jpeg(Data)
  }

  static func length(_ header: Data, video: Bool) throws -> Int {
    guard header.count == 4 else { throw RemoteError.invalid }
    let n = header.reduce(0) { ($0 << 8) | Int($1) }
    guard (2...(video ? maxImage + 1 : maxControl + 1)).contains(n) else {
      throw RemoteError.oversized
    }
    return n
  }

  static func message(_ payload: Payload) throws -> Data {
    var bytes = Data()
    switch payload {
    case .packet(let packet):
      bytes.append(0)
      bytes.append(try JSONEncoder().encode(packet))
      guard bytes.count <= maxControl + 1 else { throw RemoteError.oversized }
    case .jpeg(let jpeg):
      guard !jpeg.isEmpty, jpeg.count <= maxImage else { throw RemoteError.oversized }
      bytes.append(1)
      bytes.append(jpeg)
    }
    var size = UInt32(bytes.count).bigEndian
    return withUnsafeBytes(of: &size) { Data($0) } + bytes
  }

  static func parse(_ bytes: Data, video: Bool) throws -> Payload {
    switch bytes.first {
    case 0 where bytes.count <= maxControl + 1:
      return .packet(try JSONDecoder().decode(Packet.self, from: bytes.dropFirst()))
    case 1 where video && bytes.count > 1 && bytes.count <= maxImage + 1:
      return .jpeg(Data(bytes.dropFirst()))
    default: throw RemoteError.invalid
    }
  }
}
