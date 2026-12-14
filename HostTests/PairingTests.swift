import Foundation
import Network
import XCTest

final class PairingTests: XCTestCase {
  @MainActor private func waitFor(_ condition: () -> Bool) async throws {
    for _ in 0..<160 {
      if condition() { return }
      try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTFail("The host did not reach the expected state")
    throw RemoteError.closed
  }

  // Only loopback, ephemeral credentials and denied control. This exercises
  // the actual host and never captures the screen or posts input.
  @MainActor func testApprovalRotationAndRevocation() async throws {
    var memory = [Ticket]()
    let host = Host(load: { [] }, save: { memory = $0 })
    XCTAssertFalse(host.listening)
    host.address = "127.0.0.1"
    host.start()
    defer { host.stop() }
    try await waitFor { host.invitation != nil }
    let invitation = try XCTUnwrap(host.invitation)
    let phone = try Link(ticket: Ticket.read(invitation.invitation))
    defer { phone.close() }
    var saved: Ticket?
    var finished = false
    phone.ready = { phone.send(.enroll("5940")) }
    phone.receive = { payload in
      guard case .packet(.approved(let item)) = payload else { return XCTFail() }
      saved = item
      phone.send(.saved)
    }
    phone.ended = { finished = true }
    phone.start()
    try await waitFor { host.code == "5940" }
    XCTAssertTrue(memory.isEmpty)
    XCTAssertNil(host.mode)
    host.approve()
    try await waitFor { saved != nil && finished && host.readyForSessions }
    let item = try XCTUnwrap(saved)
    XCTAssertNotEqual(item.key, invitation.key)
    XCTAssertEqual([item], memory)
    XCTAssertNil(host.invitation)
    let controller = try Link(ticket: item)
    defer { controller.close() }
    var denied = false
    controller.ready = { controller.send(.start(.remote)) }
    controller.receive = { item in
      if case .packet(.error) = item { denied = true }
    }
    controller.start()
    try await waitFor { denied }
    XCTAssertNil(host.mode)
    host.forget()
    XCTAssertNil(host.paired)
    XCTAssertTrue(memory.isEmpty)
    XCTAssertFalse(host.listening)
  }
}
