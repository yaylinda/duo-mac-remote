import AppKit
import Network
import SwiftUI

final class Host: ObservableObject {
  @Published private(set) var paired: Ticket?
  @Published private(set) var invitation: Ticket?
  @Published private(set) var code: String?
  @Published private(set) var listening = false
  @Published private(set) var mode: Mode?
  @Published var name = "My Mac"
  @Published var address = ""
  @Published var addresses = [String]()
  @Published var notice: String?
  @Published var screenAllowed = false
  @Published var inputAllowed = false
  @Published var permitControl = false

  private var listener: NWListener?
  private var link: Link?
  private var peer: Peer?
  private let input = MacInput()
  private var stream: DisplayStream?
  private var expiry: Timer?
  private var lastTicket: Ticket?
  private var delivery = false
  private var rotating = false
  private(set) var readyForSessions = false

  private let save: ([Ticket]) throws -> Void
  private var storageReady = true
  init(
    load: () throws -> [Ticket] = Vault.load,
    save: @escaping ([Ticket]) throws -> Void = Vault.store
  ) {
    self.save = save
    do { paired = try load().first } catch {
      storageReady = false
      notice = "Couldn’t read Keychain. Unlock it and reopen Duo Host."
    }
    if let paired { name = paired.name }
    refresh()
    let center = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
    ] {
      center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in self?.stop()
      }
    }
    DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main
    ) { [weak self] _ in self?.stop() }
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in self?.stop() }
  }

  func refresh() {
    screenAllowed = CGPreflightScreenCaptureAccess()
    inputAllowed = AXIsProcessTrusted()
    addresses = Self.interfaces()
    if !listening && !addresses.contains(address) {
      address =
        paired.flatMap { addresses.contains($0.address) ? $0.address : nil } ?? addresses.first
        ?? ""
    }
  }

  static func interfaces() -> [String] {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0 else { return [] }
    defer { freeifaddrs(head) }
    var current = head
    var result = Set<String>()
    while let interface = current?.pointee {
      current = interface.ifa_next
      guard let ptr = interface.ifa_addr, ptr.pointee.sa_family == AF_INET,
        interface.ifa_flags & UInt32(IFF_UP) != 0
      else { continue }
      var str = [CChar](repeating: 0, count: Int(NI_MAXHOST))
      if getnameinfo(
        ptr, socklen_t(ptr.pointee.sa_len), &str, socklen_t(str.count), nil, 0, NI_NUMERICHOST) == 0
      {
        let ip = String(cString: str)
        if Ticket.isPrivate(ip) { result.insert(ip) }
      }
    }
    return result.sorted { (priority($0), $0) < (priority($1), $1) }
  }

  static func priority(_ ip: String) -> Int {
    if ip.hasPrefix("100.") { return 0 }
    return ip == "127.0.0.1" ? 2 : 1
  }

  func start() {
    guard storageReady, !listening, addresses.contains(address) else { return }
    let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
    var key = paired ?? Ticket(name: label, address: address)
    key.address = address
    guard key.isValid else {
      notice = "Choose a private address and a Mac name."
      return
    }
    notice = nil
    do {
      let enrollment = paired == nil
      let next = try SecureNetwork.listen(key)
      listener = next
      lastTicket = key
      listening = true
      next.stateUpdateHandler = { [weak self, weak next] state in
        guard let self, let next, self.listener === next else { return }
        switch state {
        case .ready:
          self.readyForSessions = !enrollment
          if enrollment, let key = self.lastTicket {
            self.invitation = key
            self.expiry = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) {
              [weak self] _ in
              self?.stop()
              self?.notice = "Code expired. Start pairing to make a fresh code."
            }
          }
        case .cancelled where self.rotating:
          self.rotating = false
          self.listener = nil
          self.listening = false
          self.start()
        case .failed:
          self.stop()
          self.notice = "Couldn’t open that address. Check Local Network access and refresh."
        default: break
        }
      }
      next.newConnectionHandler = { [weak self, weak next] socket in
        guard let self, let next, self.listener === next, self.link == nil,
          !self.rotating, !self.delivery, enrollment == (self.paired == nil)
        else {
          socket.cancel()
          return
        }
        self.accept(socket)
      }
      next.start(queue: .main)
    } catch {
      stop()
      notice = "Unable to start sharing on this address."
    }
  }

  private func accept(_ socket: NWConnection) {
    let connection = Link(socket)
    link = connection
    peer = Peer(pairing: paired == nil)
    connection.receive = { [weak self, weak connection] item in
      guard let self, let connection, self.link === connection, case .packet(let command) = item
      else { return }
      self.handle(command, connection)
    }
    connection.ended = { [weak self, weak connection] in
      guard let self, let connection, self.link === connection else { return }
      self.clearSession()
      if self.delivery { self.restart() }
    }
    connection.start()
  }

  private func handle(_ packet: Packet, _ connection: Link) {
    guard let peer else { return }
    if case .start(let requested) = packet {
      refresh()
      if requested.video && !screenAllowed {
        fail("Allow Screen Recording in Duo Host on the Mac, then reconnect.", connection)
        return
      }
      if requested.control && (!inputAllowed || !permitControl) {
        fail("Enable Accessibility and Allow control in Duo Host, then reconnect.", connection)
        return
      }
    }
    if case .input = packet, !permitControl || !AXIsProcessTrusted() {
      fail("Input access was turned off on the Mac.", connection)
      return
    }
    do { try peer.request(packet, perform: input.perform) } catch {
      connection.close()
      return
    }
    switch peer.phase {
    case .confirming(let code):
      self.code = code
      NSApp?.activate(ignoringOtherApps: true)
      NSApp?.windows.first(where: { $0.title == "Duo Host" })?.makeKeyAndOrderFront(nil)
    case .active(let mode):
      guard case .start = packet else { return }
      self.mode = mode
      connection.send(.active(mode))
      if !mode.video {
        stream?.stop()
        stream = nil
      } else if stream == nil {
        startVideo(connection)
      }
    case .closed: connection.close()
    default: break
    }
  }

  private func startVideo(_ connection: Link) {
    let capture = DisplayStream()
    stream = capture
    capture.onFrame = { [weak connection] bytes, done in connection?.write(.jpeg(bytes), done: done)
    }
    capture.onFailure = { [weak self, weak connection] in
      guard let self, let connection, self.link === connection else { return }
      self.fail(
        "Screen sharing stopped. Check Screen Recording permission and restart Duo Host.",
        connection)
    }
    Task { @MainActor in await capture.start() }
  }

  private func fail(_ message: String, _ connection: Link) {
    notice = message
    peer?.end(perform: input.perform)
    stream?.stop()
    connection.send(.error(message)) { [weak connection] in connection?.close() }
  }

  func approve() {
    guard let invitation, let peer, let link, code != nil else { return }
    let newKey = Ticket(id: invitation.id, name: invitation.name, address: invitation.address)
    do {
      try peer.approve()
      try save([newKey])
      paired = newKey
      self.invitation = nil
      code = nil
      delivery = true
      expiry?.invalidate()
      expiry = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { [weak self] _ in
        self?.restart()
      }
      link.send(.approved(newKey))
    } catch {
      stop()
      notice = "Couldn’t save this pairing in Keychain."
    }
  }

  private func restart() {
    guard delivery else { return }
    // Wait for NWListener to release the invitation socket before binding the
    // same address under the new credential. A stopped host must never restart.
    delivery = false
    rotating = true
    expiry?.invalidate()
    expiry = nil
    link?.close()
    lastTicket = nil
    listener?.cancel()
  }

  private func clearSession() {
    stream?.stop()
    stream = nil
    peer?.end(perform: input.perform)
    peer = nil
    link = nil
    mode = nil
    code = nil
  }

  func stop() {
    readyForSessions = false
    rotating = false
    delivery = false
    expiry?.invalidate()
    expiry = nil
    invitation = nil
    listener?.cancel()
    listener = nil
    lastTicket = nil
    listening = false
    permitControl = false
    link?.close()
    clearSession()
  }

  func forget() {
    stop()
    do {
      try save([])
      paired = nil
      notice = nil
    } catch { notice = "Couldn’t delete the pairing. Sharing is off." }
  }
}
