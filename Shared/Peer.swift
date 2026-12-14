import Foundation

// A connection is either a one-time pairing channel or a session. Only a
// fresh TLS connection using the newly saved credential can request input.
final class Peer {
  enum Phase: Equatable {
    case invitation
    case confirming(String)
    case delivering, waiting
    case active(Mode)
    case closed
  }
  private(set) var phase: Phase
  private var access = Access()

  init(pairing: Bool) { phase = pairing ? .invitation : .waiting }

  func request(_ packet: Packet, perform: (Input) -> Void) throws {
    switch (phase, packet) {
    case (.invitation, .enroll(let code))
    where code.utf8.count == 4 && code.utf8.allSatisfy({ (48...57).contains($0) }):
      phase = .confirming(code)
    case (.delivering, .saved):
      phase = .closed
    case (.waiting, .start(let mode)) where mode != .desktop:
      phase = .active(mode)
      access.change(to: mode) {}
    case (.active, .start(let mode)):
      phase = .active(mode)
      access.change(to: mode) { perform(.drag(false)) }
    case (.active, .input(let action)):
      guard access.accepts(action) else { throw RemoteError.invalid }
      perform(action)
    default: throw RemoteError.invalid
    }
  }

  func approve() throws {
    guard case .confirming = phase else { throw RemoteError.invalid }
    phase = .delivering
  }

  func end(perform: (Input) -> Void) {
    phase = .closed
    access.change(to: nil) { perform(.drag(false)) }
  }
}
