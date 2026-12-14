import Foundation
import Network
import XCTest

@testable import RemoteCore

final class CoreTests: XCTestCase {
  func testTicket() throws {
    let item = Ticket(name: "Test", address: "100.64.0.1")
    XCTAssertEqual(try Ticket.read(item.invitation), item)
    XCTAssertNotEqual(item.key, Ticket(name: "Test", address: "100.64.0.1").key)
    for address in [
      "0.0.0.0", "8.8.8.8", "100.128.0.1", "100.63.0.1", "127.1", "example.org", "::1",
      "172.32.0.1",
    ] {
      XCTAssertThrowsError(try Ticket.read(Ticket(name: "Test", address: address).invitation))
    }
    for address in ["192.168.1.12", "172.31.0.21", "10.5.7.1", "100.127.5.3"] {
      XCTAssertTrue(Ticket.isPrivate(address))
    }
    XCTAssertThrowsError(try Ticket.read("duo1:invalid"))
  }

  func testPermissions() {
    var state = Access()
    var releases = 0
    XCTAssertFalse(state.accepts(.click(right: false)))
    state.change(to: .view) {}
    XCTAssertFalse(state.accepts(.drag(true)))
    state.change(to: .remote) {}
    XCTAssertEqual(state.mode?.video, false)
    XCTAssertFalse(state.accepts(.point(-1, 0.5)))
    XCTAssertFalse(state.accepts(.type("long", [])))
    XCTAssertFalse(state.accepts(.move(.nan, 0)))
    XCTAssertTrue(state.accepts(.drag(true)))
    XCTAssertFalse(state.accepts(.click(right: true)))
    state.change(to: nil) { releases += 1 }
    XCTAssertEqual(releases, 1)
    XCTAssertFalse(state.accepts(.move(2, 3)))
  }

  func testFrameBounds() throws {
    XCTAssertThrowsError(try Wire.length(Data([0xff, 0xff, 0xff, 0xff]), video: true))
    XCTAssertThrowsError(try Wire.length(Data([0, 0, 32, 0]), video: false))
    XCTAssertThrowsError(try Wire.parse(Data([1, 2, 3]), video: false))
    XCTAssertThrowsError(try Wire.parse(Data([3, 0]), video: true))
    let p = Packet.input(.type("z", [.command, .shift]))
    let data = try Wire.message(.packet(p))
    XCTAssertEqual(try Wire.length(data.prefix(4), video: false), data.count - 4)
    guard case .packet(let decoded) = try Wire.parse(data.dropFirst(4), video: false) else {
      return XCTFail()
    }
    XCTAssertEqual(decoded, p)
  }

  @MainActor func testLoopback() async throws { try await exchange(wrongKey: false) }
  @MainActor func testWrongKey() async throws { try await exchange(wrongKey: true) }
  @MainActor private func exchange(wrongKey: Bool) async throws {
    let ticket = Ticket(name: "Local", address: "127.0.0.1")
    let listener = try SecureNetwork.listen(ticket, port: 0)
    let done = expectation(description: "Handshake and exchange")
    // NWListener and Link deliver every callback on the main queue.
    final class Exchange: @unchecked Sendable {
      var client: Link?
      var server: Link?
      var accepted = false
      var rejected = false
    }
    let state = Exchange()
    defer {
      state.client?.ended = {}
      state.client?.close()
      state.server?.close()
      listener.cancel()
    }
    listener.newConnectionHandler = { socket in
      state.server = Link(socket)
      state.server?.ready = { state.accepted = true }
      state.server?.receive = { payload in
        guard case .packet(.start(.view)) = payload else { return XCTFail() }
        state.server?.send(.active(.view))
        state.server?.write(.jpeg(Data([1, 2, 3])))
      }
      state.server?.start()
    }
    listener.stateUpdateHandler = { phase in
      guard case .ready = phase, let port = listener.port else { return }
      do {
        state.client = try Link(
          ticket: wrongKey ? Ticket(name: "Local", address: "127.0.0.1") : ticket,
          port: port.rawValue)
        state.client?.ready = { state.client?.send(.start(.view)) }
        state.client?.receive = { payload in
          if case .jpeg(let data) = payload {
            XCTAssertEqual(data, Data([1, 2, 3]))
            done.fulfill()
          }
        }
        state.client?.ended = {
          state.rejected = true
          done.fulfill()
        }
        state.client?.start()
      } catch {
        XCTFail()
        done.fulfill()
      }
    }
    listener.start(queue: .main)
    await fulfillment(of: [done], timeout: 14)
    XCTAssertEqual(state.accepted, !wrongKey)
    XCTAssertEqual(state.rejected, wrongKey)
  }
}
