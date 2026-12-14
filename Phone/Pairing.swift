import AVFoundation
import SwiftUI
import VisionKit

struct Pairing: View {
  let pair: (String) -> Void
  @State private var text = ""
  @State private var scanning = false
  @State private var notice: String?
  @Environment(\.dismiss) var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          Text(
            "On your Mac, open Duo Host and choose the private address you want to use. Click Pair a Duo."
          ).foregroundStyle(Color.mist)
          if scanning {
            Scanner { value in
              scanning = false
              pair(value)
            } failed: {
              scanning = false
              notice = "Camera unavailable. Paste the pairing code instead."
            }
            .frame(height: 260).clipShape(.rect(cornerRadius: 24))
          } else {
            Button {
              Task {
                if DataScannerViewController.isSupported,
                  await AVCaptureDevice.requestAccess(for: .video),
                  DataScannerViewController.isAvailable
                {
                  scanning = true
                } else {
                  notice = "Camera unavailable. Paste the pairing code instead."
                }
              }
            } label: {
              Label("Scan QR code", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
            }
            .buttonStyle(Pill(selected: true))
          }
          if let notice { Text(notice).font(.subheadline).foregroundStyle(.orange) }
          Text("Or paste a pairing code").font(.headline)
          SecureField("One-time code", text: $text)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .padding().background(Color.card, in: .rect(cornerRadius: 16))
          Button("Continue") {
            if (try? Ticket.read(text)) != nil {
              pair(text)
            } else {
              notice = "Use the full code from Duo Host."
            }
          }.buttonStyle(Pill()).disabled(text.isEmpty)
          Text("Approve only if both devices show the same number.").font(.footnote)
            .foregroundStyle(Color.mist)
        }.padding(24)
      }.background(Color.pine).navigationTitle("Pair a Mac")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
    }
  }
}

struct Scanner: UIViewControllerRepresentable {
  let pair: (String) -> Void
  let failed: () -> Void
  func makeCoordinator() -> Coordinator { Coordinator(pair: pair) }
  func makeUIViewController(context: Context) -> DataScannerViewController {
    let camera = DataScannerViewController(
      recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
    camera.delegate = context.coordinator
    DispatchQueue.main.async {
      do { try camera.startScanning() } catch { failed() }
    }
    return camera
  }
  func updateUIViewController(_ uiViewController: DataScannerViewController, context: Context) {}
  static func dismantleUIViewController(
    _ uiViewController: DataScannerViewController, coordinator: Coordinator
  ) { uiViewController.stopScanning() }
  final class Coordinator: NSObject, DataScannerViewControllerDelegate {
    let pair: (String) -> Void
    var complete = false
    init(pair: @escaping (String) -> Void) { self.pair = pair }
    func dataScanner(
      _ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
      allItems: [RecognizedItem]
    ) {
      guard !complete else { return }
      for item in addedItems {
        if case .barcode(let code) = item, let text = code.payloadStringValue,
          (try? Ticket.read(text)) != nil
        {
          complete = true
          scanner.stopScanning()
          pair(text)
          return
        }
      }
    }
  }
}
