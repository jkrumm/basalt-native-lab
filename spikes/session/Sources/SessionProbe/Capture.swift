import CoreMedia
import Foundation
import ScreenCaptureKit

/// A ScreenCaptureKit stream of this window: counts frames, distinct frames and single-colour frames.
final class CaptureProbe: NSObject, SCStreamOutput, SCStreamDelegate {
    private let lock = NSLock()
    private var frames = 0
    private var blank = 0
    private var hashes = Set<UInt64>()
    private var blankHashes = Set<UInt64>()
    private(set) var status = "skipped"   // skipped | denied | ok | blank | none | error:<why>
    private(set) var secs = 0.0
    private var stream: SCStream?

    var summary: String {
        lock.lock(); defer { lock.unlock() }
        let nonblankDistinct = hashes.subtracting(blankHashes).count
        return "capture=\(status) frames=\(frames) distinct=\(hashes.count) nonblank_distinct=\(nonblankDistinct) blank=\(blank) secs=\(Int(secs))"
    }

    func run(windowID: CGWindowID, size: CGSize, scale: CGFloat, seconds: Double) async {
        guard CGPreflightScreenCaptureAccess() else { status = "denied"; return }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let window = content.windows.first(where: { $0.windowID == windowID }) else {
                status = "none"; return
            }
            let cfg = SCStreamConfiguration()
            cfg.width = Int(size.width * scale)
            cfg.height = Int(size.height * scale)
            cfg.pixelFormat = kCVPixelFormatType_32BGRA
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: 120)
            cfg.queueDepth = 6
            cfg.showsCursor = false
            let s = SCStream(filter: SCContentFilter(desktopIndependentWindow: window), configuration: cfg, delegate: self)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "capture"))
            stream = s
            try await s.startCapture()
            let start = nowMs()
            try await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            secs = (nowMs() - start) / 1000
            try await s.stopCapture()
            settle()
        } catch {
            status = "error:\(String(describing: error).replacingOccurrences(of: " ", with: "_").prefix(80))"
        }
    }

    private func settle() {
        lock.lock(); defer { lock.unlock() }
        let nonblank = hashes.subtracting(blankHashes).count
        status = frames == 0 ? "none" : (nonblank == 0 || blank == frames ? "blank" : "ok")
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sb.isValid,
              let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = atts.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete,
              let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), stride = CVPixelBufferGetBytesPerRow(pb)
        let words = w / 2   // two BGRA pixels a word
        var hash: UInt64 = 0xcbf29ce484222325
        var allSame = true
        let first = base.loadUnaligned(as: UInt64.self)
        for y in 0..<h {
            let row = base + y * stride
            for x in 0..<words {
                let v = row.loadUnaligned(fromByteOffset: x * 8, as: UInt64.self)
                hash = (hash ^ v) &* 0x100000001b3
                if v != first { allSame = false }
            }
        }
        // the first word of an all-one-colour frame is two equal pixels
        if allSame && UInt32(truncatingIfNeeded: first) != UInt32(truncatingIfNeeded: first >> 32) { allSame = false }
        lock.lock()
        frames += 1
        hashes.insert(hash)
        if allSame { blank += 1; blankHashes.insert(hash) }
        lock.unlock()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.lock(); defer { lock.unlock() }
        if status == "skipped" { status = "error:stopped" }
    }
}
