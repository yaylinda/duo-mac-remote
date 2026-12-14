import SwiftUI

@main struct DuoRemote: App {
  @State private var remote = Remote()
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      ZStack {
        Color.pine.ignoresSafeArea()
        if remote.mode != nil {
          Session(remote: remote)
        } else if let status = remote.connecting {
          VStack(spacing: 24) {
            if let code = remote.pairingCode {
              Image(systemName: "lock.shield").font(.largeTitle).foregroundStyle(Color.lime)
              Text(code).font(.system(size: 58, weight: .semibold, design: .monospaced))
            } else {
              ProgressView().controlSize(.large)
            }
            Text(status).font(.title3.bold()).multilineTextAlignment(.center)
            Button("Cancel") { remote.end() }.buttonStyle(Pill())
          }.padding()
        } else {
          Library(remote: remote)
        }
        if phase != .active && remote.mode != nil {
          Color.pine.ignoresSafeArea().overlay(Image(systemName: "lock.fill").font(.largeTitle))
        }
      }
      .preferredColorScheme(.dark).tint(.lime)
      .alert(
        "Duo Remote",
        isPresented: Binding(get: { remote.alert != nil }, set: { if !$0 { remote.alert = nil } })
      ) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(remote.alert ?? "")
      }
      .onChange(of: phase) { _, next in
        if next == .background { remote.end() }
      }
    }
  }
}

struct Library: View {
  let remote: Remote
  @State private var pairing = false
  @State private var edit: Ticket?
  @State private var showPractice = false

  var body: some View {
    GeometryReader { geo in
      let division = geo.reservedRegions(kind: .division).first?.frame
      let width =
        division.map { $0.height > $0.width ? max(280, $0.minX - 8) : geo.size.width }
        ?? geo.size.width
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          HStack {
            Text("Macs").font(.system(.largeTitle, design: .rounded, weight: .bold))
            Spacer()
            Button {
              pairing = true
            } label: {
              Image(systemName: "plus").font(.title3.bold()).frame(width: 48, height: 48)
                .foregroundStyle(Color.lime).background(Color.raised, in: Circle())
            }.accessibilityLabel("Pair a Mac")
          }
          if let banner = remote.banner {
            Label(banner, systemImage: "checkmark.circle.fill").foregroundStyle(Color.lime)
          }
          ForEach(Array(remote.macs.enumerated()), id: \.element.id) { i, mac in
            macCard(mac, i)
          }
          if remote.macs.isEmpty {
            VStack(spacing: 16) {
              VStack(spacing: 8) {
                Image(systemName: "qrcode.viewfinder").font(.system(size: 34)).foregroundStyle(
                  Color.lime)
                Text("Connect your first Mac").font(.title3.bold())
                Text("Open Duo Host on your Mac. Choose Pair a Duo, then scan the code here.").font(
                  .subheadline
                ).multilineTextAlignment(.center).foregroundStyle(Color.mist).lineSpacing(2)
              }
              Button {
                pairing = true
              } label: {
                Label("Pair a Mac", systemImage: "plus").frame(maxWidth: .infinity)
              }.buttonStyle(Pill(selected: true))
            }.padding(22).background(Color.card, in: .rect(cornerRadius: 26))
          }
          if remote.macs.isEmpty || showPractice {
            macCard(nil, 0)
          } else {
            Button("Show practice Mac") { showPractice = true }.font(.subheadline).padding()
          }
        }.padding(.horizontal, 20).padding(.vertical, 16).frame(maxWidth: 570)
          .frame(maxWidth: .infinity)
      }
      .frame(
        width: width,
        height: division.map { $0.width > $0.height ? max(160, $0.minY - 6) : geo.size.height }
          ?? geo.size.height
      )
      .frame(
        maxWidth: .infinity, maxHeight: .infinity,
        alignment: division == nil ? .center : .topLeading)
    }
    .sheet(isPresented: $pairing) {
      Pairing { text in
        pairing = false
        remote.pair(text)
      }
    }
    .sheet(item: $edit) { item in EditMac(ticket: item, remote: remote) }
  }

  func macCard(_ mac: Ticket?, _ index: Int) -> some View {
    VStack(spacing: 19) {
      HStack(spacing: 15) {
        Laptop(index: index)
        VStack(alignment: .leading, spacing: 6) {
          Text(mac?.name ?? "Practice Mac").font(.title3.bold()).lineLimit(2)
          Label(
            mac == nil ? "Demo · stays on this device" : "Paired",
            systemImage: mac == nil ? "sparkles" : "lock.fill"
          )
          .font(.caption).foregroundStyle(Color.mist)
        }
        Spacer(minLength: 0)
        if let mac {
          Button {
            edit = mac
          } label: {
            Image(systemName: "ellipsis").frame(width: 44, height: 44)
          }
          .foregroundStyle(Color.mist).accessibilityLabel("Edit " + mac.name)
        }
      }
      HStack(spacing: 10) {
        Button {
          if let mac { remote.connect(mac, start: .view) } else { remote.demo(.desktop) }
        } label: {
          Label("Desktop", systemImage: "display").frame(maxWidth: .infinity)
        }
        .buttonStyle(Pill(selected: true))
        Button {
          if let mac { remote.connect(mac, start: .remote) } else { remote.demo(.remote) }
        } label: {
          Label("Remote", systemImage: "rectangle.and.hand.point.up.left").frame(
            maxWidth: .infinity)
        }
        .buttonStyle(Pill())
      }.lineLimit(1).minimumScaleFactor(0.76)
    }.padding(18).background(Color.card, in: .rect(cornerRadius: 26))
  }
}

struct EditMac: View {
  @State var ticket: Ticket
  let remote: Remote
  @State private var confirm = false
  @Environment(\.dismiss) var dismiss
  var body: some View {
    NavigationStack {
      Form {
        Section("Mac name") { TextField("Mac name", text: $ticket.name) }
        Section {
          TextField("Private IPv4 address", text: $ticket.address).keyboardType(.decimalPad)
        } header: {
          Text("Address")
        } footer: {
          Text(
            "Use the private address displayed in Duo Host. Switch to the Mac’s Tailscale address for cellular."
          )
        }
        Button("Forget Mac", role: .destructive) { confirm = true }
      }
      .navigationTitle("Edit Mac")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") {
            if remote.save(remote.macs.map { $0.id == ticket.id ? ticket : $0 }) { dismiss() }
          }.disabled(!ticket.isValid)
        }
      }
      .confirmationDialog("Forget this Mac on this phone?", isPresented: $confirm) {
        Button("Forget Mac", role: .destructive) {
          if remote.save(remote.macs.filter { $0.id != ticket.id }) { dismiss() }
        }
      } message: {
        Text("To revoke access or pair again, also choose Forget Duo on the Mac.")
      }
    }
  }
}
