import CoreImage.CIFilterBuiltins
import SwiftUI

@main struct DuoHost: App {
  @StateObject private var host = Host()

  var body: some Scene {
    Window("Duo Host", id: "host") {
      HostView(host: host)
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in host.refresh() }
    }
    .windowResizability(.contentSize)
    MenuBarExtra {
      HostMenu(host: host)
    } label: {
      Label(
        host.mode == nil ? "Duo Host" : "Duo connected",
        systemImage: host.mode != nil
          ? "rectangle.connected.to.line.below"
          : (host.listening ? "dot.radiowaves.left.and.right" : "laptopcomputer"))
    }
  }
}

struct HostMenu: View {
  @ObservedObject var host: Host
  @Environment(\.openWindow) var openWindow
  var body: some View {
    Text(
      host.mode.map { $0.control ? "Control active" : "Screen visible" }
        ?? (host.listening ? "Listening" : "Sharing off"))
    Button("Show Duo Host") {
      openWindow(id: "host")
      NSApp.activate(ignoringOtherApps: true)
    }
    if host.listening { Button("Stop sharing", role: .destructive) { host.stop() } }
    Divider()
    Button("Quit Duo Host") {
      host.stop()
      NSApp.terminate(nil)
    }
  }
}

struct HostView: View {
  @ObservedObject var host: Host
  @State private var confirmForget = false
  private var status: String {
    if let mode = host.mode {
      switch mode {
      case .view: return "Viewing your screen"
      case .desktop: return "Desktop control active"
      case .remote: return "Remote active · video off"
      }
    }
    if host.code != nil { return "Confirm pairing" }
    if host.invitation != nil { return "Scan with Duo Remote" }
    return host.listening ? "Ready for your Duo" : "Sharing is off"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      HStack {
        Image(systemName: "laptopcomputer").font(.title)
        Text(status).font(.title2.bold())
        Spacer()
        Circle().fill(host.listening ? .green : .secondary).frame(width: 10)
      }
      if host.listening {
        Text(host.name + "  ·  " + host.address).foregroundStyle(.secondary)
      } else {
        if host.paired == nil {
          TextField("Name this Mac", text: $host.name).textFieldStyle(.roundedBorder)
        }
        HStack {
          Picker("Listen on", selection: $host.address) {
            ForEach(host.addresses, id: \.self) { address in
              Text(address == "127.0.0.1" ? "This Mac only (Simulator)" : address).tag(address)
            }
          }
          Button {
            host.refresh()
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .accessibilityLabel("Refresh addresses")
        }
        Text(
          "Use your Tailscale address for cellular, or the Mac’s Wi-Fi address at home. Only the selected address accepts connections."
        ).foregroundStyle(.secondary)
      }
      if let code = host.code {
        Text("Approve only if this number matches the one on your phone.")
        Text(code).font(.system(size: 38, weight: .bold, design: .monospaced)).frame(
          maxWidth: .infinity)
        Button("Approve this Duo") { host.approve() }.buttonStyle(.borderedProminent).controlSize(
          .large)
      } else if let invite = host.invitation {
        if let qr = qrImage(invite.invitation) {
          Image(nsImage: qr).interpolation(.none).resizable().frame(width: 190, height: 190)
            .padding(12).background(.white, in: RoundedRectangle(cornerRadius: 16)).frame(
              maxWidth: .infinity
            )
            .accessibilityLabel("Pairing QR code")
        }
        Text("Keep this code private. It expires in two minutes.").foregroundStyle(.secondary)
        Button("Copy pairing code for Simulator") {
          let board = NSPasteboard.general
          board.clearContents()
          board.setString(invite.invitation, forType: .string)
        }
      } else if host.paired != nil {
        Label("One paired Duo", systemImage: "checkmark.shield")
      }
      Divider()
      HStack {
        Label(
          "Screen Recording", systemImage: host.screenAllowed ? "checkmark.circle.fill" : "display")
        Spacer()
        if !host.screenAllowed {
          Button("Allow Desktop…") {
            _ = CGRequestScreenCaptureAccess()
            host.refresh()
            if !host.screenAllowed { settings("ScreenCapture") }
          }
        } else {
          Text("Allowed").foregroundStyle(.secondary)
        }
      }
      HStack {
        Label(
          "Accessibility",
          systemImage: host.inputAllowed ? "checkmark.circle.fill" : "hand.point.up.left")
        Spacer()
        if !host.inputAllowed {
          Button("Open Settings…") { settings("Accessibility") }
        } else {
          Text("Allowed").foregroundStyle(.secondary)
        }
      }
      Toggle("Allow control while sharing", isOn: $host.permitControl)
        .disabled(!host.inputAllowed)
        .onChange(of: host.permitControl) { _, on in
          if !on && host.mode?.control == true { host.stop() }
        }
      Text(
        "Desktop shares the main display. Remote sends input without video. Stop sharing here or from the menu bar."
      ).foregroundStyle(.secondary)
      if let notice = host.notice { Text(notice).foregroundStyle(.orange) }
      HStack {
        if host.paired != nil {
          Button("Forget Duo…", role: .destructive) { confirmForget = true }
        }
        Spacer()
        if host.listening {
          Button(host.invitation == nil ? "Stop sharing" : "Cancel pairing", role: .destructive) {
            host.stop()
          }
          .buttonStyle(.borderedProminent).tint(.red)
        } else {
          Button(host.paired == nil ? "Pair a Duo" : "Start sharing") { host.start() }
            .buttonStyle(.borderedProminent).disabled(host.address.isEmpty)
        }
      }.controlSize(.large)
    }.padding(24).frame(width: 430).fixedSize(horizontal: false, vertical: true)
      .confirmationDialog("Stop sharing and remove this Duo?", isPresented: $confirmForget) {
        Button("Forget Duo", role: .destructive) { host.forget() }
      }
  }

  func settings(_ panel: String) {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + panel)
    {
      NSWorkspace.shared.open(url)
    }
  }

  func qrImage(_ text: String) -> NSImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    guard let result = filter.outputImage,
      let image = CIContext().createCGImage(result, from: result.extent)
    else { return nil }
    return NSImage(cgImage: image, size: .zero)
  }
}
