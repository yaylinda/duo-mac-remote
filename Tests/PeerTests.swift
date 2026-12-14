import XCTest

@testable import RemoteCore

final class PeerTests: XCTestCase {
  func testPairingLinkCanNeverControl() throws {
    let peer = Peer(pairing: true)
    let block: (Input) -> Void = { _ in XCTFail() }
    XCTAssertThrowsError(try peer.approve())
    XCTAssertThrowsError(try peer.request(.start(.remote), perform: block))
    XCTAssertThrowsError(try peer.request(.enroll("x123"), perform: block))
    try peer.request(.enroll("0421"), perform: block)
    XCTAssertEqual(peer.phase, .confirming("0421"))
    try peer.approve()
    XCTAssertThrowsError(try peer.request(.input(.type("a", [])), perform: block))
    try peer.request(.saved, perform: block)
    XCTAssertThrowsError(try peer.request(.start(.view), perform: block))
  }

  func testViewAndDisconnect() throws {
    let peer = Peer(pairing: false)
    var actions: [Input] = []
    let record: (Input) -> Void = { actions.append($0) }
    XCTAssertThrowsError(try peer.request(.start(.desktop), perform: record))
    try peer.request(.start(.view), perform: record)
    XCTAssertThrowsError(try peer.request(.input(.drag(true)), perform: record))
    try peer.request(.start(.desktop), perform: record)
    try peer.request(.input(.drag(true)), perform: record)
    peer.end(perform: record)
    peer.end(perform: record)
    XCTAssertEqual(actions, [.drag(true), .drag(false)])
    XCTAssertThrowsError(try peer.request(.input(.media(.playPause)), perform: record))
  }
}
