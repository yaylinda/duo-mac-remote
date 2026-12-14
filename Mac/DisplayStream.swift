import AppKit
import CoreImage
import ScreenCaptureKit

// Separate output queue and one in-flight JPEG. Skip frames under backpressure
// rather than letting old desktop frames accumulate on a slow cellular link.
final class DisplayStream: NSObject, SCStreamOutput, SCStreamDelegate {
  private let frames = DispatchQueue(label: "DuoHost.frames", qos: .userInitiated)
  private let context = CIContext(options: [.cacheIntermediates: false])
  private var busy = false  // frames queue only
  private var capture: SCStream?
  private var stopped = false  // main queue only
  var onFrame: (Data, @escaping () -> Void) -> Void = { _, done in done() }
  var onFailure: () -> Void = {}

  @MainActor func start() async {
    do {
      let content = try await SCShareableContent.excludingDesktopWindows(
        false, onScreenWindowsOnly: true)
      guard !stopped else { return }
      guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
      else {
        onFailure()
        return
      }
      let filter = SCContentFilter(display: display, excludingWindows: [])
      let config = SCStreamConfiguration()
      config.width = min(display.width, 1440)
      config.height = max(1, display.height * config.width / display.width)
      config.minimumFrameInterval = CMTime(value: 1, timescale: 12)
      config.queueDepth = 3
      config.showsCursor = true
      config.capturesAudio = false
      config.pixelFormat = kCVPixelFormatType_32BGRA
      let stream = SCStream(filter: filter, configuration: config, delegate: self)
      try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: frames)
      capture = stream
      try await stream.startCapture()
      if stopped { try? await stream.stopCapture() }
    } catch {
      if !stopped { onFailure() }
    }
  }

  func stop() {
    stopped = true
    capture?.stopCapture(completionHandler: nil)
    capture = nil
  }

  func stream(_ stream: SCStream, didStopWithError error: Error) {
    DispatchQueue.main.async { [weak self] in
      guard let self, !self.stopped else { return }
      self.onFailure()
    }
  }

  func stream(
    _ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType
  ) {
    guard !busy, type == .screen, buffer.isValid,
      let info = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]],
      let state = info.first?[.status] as? Int, state == SCFrameStatus.complete.rawValue,
      let pixel = buffer.imageBuffer
    else { return }
    autoreleasepool {
      guard
        let jpeg = context.jpegRepresentation(
          of: CIImage(cvPixelBuffer: pixel),
          colorSpace: CGColorSpaceCreateDeviceRGB(),
          options: [
            CIImageRepresentationOption(
              rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.63
          ]),
        jpeg.count <= Wire.maxImage
      else { return }
      busy = true
      DispatchQueue.main.async { [weak self] in
        guard let self, !self.stopped else { return }
        self.onFrame(jpeg) { [weak self] in
          self?.frames.async { [weak self] in self?.busy = false }
        }
      }
    }
  }
}
