import Foundation
import Network
import Security

enum SecureNetwork {
  // Restrict the TLS handshake to this PSK suite, including on the server.
  static let cipher = UInt16(TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256)
  static func parameters(_ key: Data) throws -> NWParameters {
    guard key.count == 32, let suite = tls_ciphersuite_t(rawValue: cipher) else {
      throw RemoteError.invalid
    }
    let tls = NWProtocolTLS.Options()
    let options = tls.securityProtocolOptions
    sec_protocol_options_set_min_tls_protocol_version(options, .TLSv12)
    sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)
    sec_protocol_options_set_tls_tickets_enabled(options, false)
    sec_protocol_options_set_tls_resumption_enabled(options, false)
    sec_protocol_options_append_tls_ciphersuite(options, suite)
    let secret = key.withUnsafeBytes { DispatchData(bytes: $0) }
    let identity = Data("DuoRemote-1".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
    sec_protocol_options_add_pre_shared_key(
      options, secret as dispatch_data_t, identity as dispatch_data_t)
    let tcp = NWProtocolTCP.Options()
    tcp.noDelay = true
    tcp.connectionTimeout = 8
    let params = NWParameters(tls: tls, tcp: tcp)
    params.allowLocalEndpointReuse = true
    return params
  }

  static func listen(_ ticket: Ticket, port: UInt16 = Ticket.port) throws -> NWListener {
    guard ticket.isValid, let address = IPv4Address(ticket.address),
      let port = NWEndpoint.Port(rawValue: port)
    else { throw RemoteError.invalid }
    let params = try parameters(ticket.key)
    params.requiredLocalEndpoint = .hostPort(host: .ipv4(address), port: port)
    return try NWListener(using: params)
  }
}

// All callbacks and connection state are serialized on the main queue.
final class Link {
  let socket: NWConnection
  private let receivesVideo: Bool
  private var stopped = false
  private var pending = 0
  private var watchdog: DispatchSourceTimer?
  private var lastReceive = ProcessInfo.processInfo.systemUptime
  var ready: () -> Void = {}
  var receive: (Wire.Payload) -> Void = { _ in }
  var ended: () -> Void = {}

  init(_ socket: NWConnection, receivesVideo: Bool = false) {
    self.socket = socket
    self.receivesVideo = receivesVideo
  }

  convenience init(ticket: Ticket, port: UInt16 = Ticket.port) throws {
    guard ticket.isValid, let ip = IPv4Address(ticket.address),
      let port = NWEndpoint.Port(rawValue: port)
    else { throw RemoteError.invalid }
    self.init(
      NWConnection(
        host: .ipv4(ip), port: port,
        using: try SecureNetwork.parameters(ticket.key)), receivesVideo: true)
  }

  func start() {
    socket.stateUpdateHandler = { [weak self] state in
      guard let self, !self.stopped else { return }
      switch state {
      case .ready:
        guard
          let metadata = self.socket.metadata(definition: NWProtocolTLS.definition)
            as? NWProtocolTLS.Metadata,
          sec_protocol_metadata_get_negotiated_tls_ciphersuite(metadata.securityProtocolMetadata)
            .rawValue == SecureNetwork.cipher
        else {
          self.close()
          return
        }
        self.lastReceive = ProcessInfo.processInfo.systemUptime
        self.ready()
        self.read(4, header: true)
      case .failed, .cancelled: self.close()
      default: break
      }
    }
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(deadline: .now() + 2, repeating: 2)
    timer.setEventHandler { [weak self] in
      guard let self else { return }
      if ProcessInfo.processInfo.systemUptime - self.lastReceive >= 10 {
        self.close()
      } else if case .ready = self.socket.state {
        self.send(.ping)
      }
    }
    timer.resume()
    watchdog = timer
    socket.start(queue: .main)
  }

  func send(_ packet: Packet, done: (() -> Void)? = nil) {
    write(.packet(packet), done: done)
  }

  func write(_ payload: Wire.Payload, done: (() -> Void)? = nil) {
    guard !stopped else { return }
    guard pending < 96, let data = try? Wire.message(payload) else {
      close()
      return
    }
    pending += 1
    socket.send(
      content: data,
      completion: .contentProcessed { [weak self] error in
        guard let self, !self.stopped else { return }
        self.pending -= 1
        if error != nil { self.close() } else { done?() }
      })
  }

  private func read(_ count: Int, header: Bool) {
    guard !stopped else { return }
    socket.receive(minimumIncompleteLength: count, maximumLength: count) {
      [weak self] bytes, _, _, error in
      guard let self, !self.stopped else { return }
      guard error == nil, let bytes, bytes.count == count else {
        self.close()
        return
      }
      do {
        if header {
          self.read(try Wire.length(bytes, video: self.receivesVideo), header: false)
        } else {
          let item = try Wire.parse(bytes, video: self.receivesVideo)
          self.lastReceive = ProcessInfo.processInfo.systemUptime
          switch item {
          case .packet(.ping): self.send(.pong)
          case .packet(.pong): break
          default: self.receive(item)
          }
          self.read(4, header: true)
        }
      } catch { self.close() }
    }
  }

  func close() {
    guard !stopped else { return }
    stopped = true
    watchdog?.cancel()
    socket.cancel()
    ended()
    ready = {}
    receive = { _ in }
    ended = {}
  }

  deinit {
    watchdog?.cancel()
    socket.cancel()
  }
}
