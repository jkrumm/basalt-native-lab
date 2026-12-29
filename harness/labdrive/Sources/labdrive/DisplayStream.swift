import AppKit
import CoreMedia
import LabdriveCore
import ScreenCaptureKit

/// Runs an async call to its end from the driver's own thread.
func blocking<T>(_ body: @escaping () async throws -> T) throws -> T {
    let done = DispatchSemaphore(value: 0)
    var result: Result<T, Error>?
    Task.detached {
        do { result = .success(try await body()) } catch { result = .failure(error) }
        done.signal()
    }
    done.wait()
    return try result!.get()   // set before the signal
}

/// The main display as it is presented: one tick a refresh with the hash of the watched region. It captures the display,
/// not the window, so it can run before the arm starts and the first frame of a launch is not lost to its start-up.
final class DisplayStream: NSObject, SCStreamOutput, SCStreamDelegate {
    private let condition = NSCondition()
    private var stream: SCStream?
    private var region: CGRect
    private var ticks: [FrameTick] = []
    private var latest: (buffer: CVPixelBuffer, timeMs: Double)?
    private var changedMs = 0.0
    private var failure: String?

    /// Main display, points. Capture runs at one pixel a point: enough to see a change, the same cost at 1x and 2x.
    let bounds: CGRect
    let refreshMs: Double

    override init() {
        bounds = CGDisplayBounds(CGMainDisplayID())
        // The mode in force, not what the panel could do: holdRefresh has set it.
        let hz = CGDisplayCopyDisplayMode(CGMainDisplayID())?.refreshRate ?? 0
        refreshMs = 1000 / (hz > 0 ? hz : Refresh.hz)
        region = CGRect(origin: .zero, size: bounds.size)
        super.init()
    }

    func start() throws {
        let size = bounds.size
        do {
            try blocking { [self] in
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { throw LabError.notRun("no main display to capture") }
                let cfg = SCStreamConfiguration()
                cfg.width = Int(size.width)
                cfg.height = Int(size.height)
                cfg.pixelFormat = kCVPixelFormatType_32BGRA
                cfg.minimumFrameInterval = .zero   // every refresh
                cfg.queueDepth = 8
                cfg.showsCursor = false
                let s = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: cfg, delegate: self)
                try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "labdrive.capture", qos: .userInteractive))
                try await s.startCapture()
                stream = s
            }
        } catch let e as LabError { throw e } catch { throw LabError.notRun("capture: \(error.localizedDescription)") }
        guard wait(ms: 3000, { $0.isEmpty ? nil : true }) != nil else { throw LabError.notRun("capture delivers no frame") }
    }

    func stop() {
        guard let s = stream else { return }
        stream = nil
        try? blocking { try await s.stopCapture() }
    }

    /// Watch a rectangle (global points) from now on; what it shows now is the first tick.
    func watch(_ rect: CGRect) {
        condition.lock()
        defer { condition.unlock() }
        region = rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        ticks = latest.map { [FrameTick(timeMs: $0.timeMs, hash: Self.hash($0.buffer, region).value)] } ?? []
        changedMs = Clock.now()
    }

    func snapshot() -> [FrameTick] {
        condition.lock()
        defer { condition.unlock() }
        return ticks
    }

    /// When the watched region last changed.
    var lastChangeMs: Double {
        condition.lock()
        defer { condition.unlock() }
        return changedMs
    }

    /// True while the watched region holds one colour only: nothing is drawn there.
    var isBlank: Bool {
        condition.lock()
        defer { condition.unlock() }
        return latest.map { Self.hash($0.buffer, region).uniform } ?? true
    }

    /// The watched region's pixels as last shown. Only from inside `wait`, or through `pixels`: both hold the lock.
    func shownPixels() -> [UInt32] {
        guard let buffer = latest?.buffer else { return [] }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let area = region.integral.intersection(CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)))
        guard let base = CVPixelBufferGetBaseAddress(buffer), !area.isEmpty else { return [] }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var pixels: [UInt32] = []
        pixels.reserveCapacity(Int(area.width) * Int(area.height))
        for y in Int(area.minY)..<Int(area.maxY) {
            let row = base + y * stride + Int(area.minX) * 4
            for x in 0..<Int(area.width) { pixels.append(row.loadUnaligned(fromByteOffset: x * 4, as: UInt32.self)) }
        }
        return pixels
    }

    func pixels() -> [UInt32] {
        condition.lock()
        defer { condition.unlock() }
        return shownPixels()
    }

    /// Every fourth pixel of `rect` (global points) as last shown, and when the display showed it. `image` is the whole of
    /// that same frame, copied only for a sample that `keeps` picks.
    func sample(_ rect: CGRect, keeps: ([UInt32]) -> Bool) -> (pixels: [UInt32], timeMs: Double, image: CGImage?)? {
        condition.lock()
        defer { condition.unlock() }
        guard let latest else { return nil }
        CVPixelBufferLockBaseAddress(latest.buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(latest.buffer, .readOnly) }
        let whole = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(latest.buffer), height: CVPixelBufferGetHeight(latest.buffer))
        let area = rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY).integral.intersection(whole)
        guard let base = CVPixelBufferGetBaseAddress(latest.buffer), !area.isEmpty else { return nil }
        let row = CVPixelBufferGetBytesPerRow(latest.buffer)
        var pixels: [UInt32] = []
        for y in stride(from: Int(area.minY), to: Int(area.maxY), by: 4) {
            for x in stride(from: Int(area.minX), to: Int(area.maxX), by: 4) {
                pixels.append((base + y * row + x * 4).loadUnaligned(as: UInt32.self))
            }
        }
        return (pixels, latest.timeMs, keeps(pixels) ? Self.image(of: latest.buffer) : nil)
    }

    /// The whole display as last shown, one pixel a point.
    func latestImage() -> CGImage? {
        condition.lock()
        defer { condition.unlock() }
        return latest.flatMap { Self.image(of: $0.buffer) }
    }

    private static func image(of buffer: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        return CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer),
                         bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)?.makeImage()
    }

    /// Looks at the ticks after every refresh until `find` answers or `ms` pass.
    func wait<T>(ms: Double, _ find: ([FrameTick]) -> T?) -> T? {
        let deadline = Date().addingTimeInterval(ms / 1000)
        condition.lock()
        defer { condition.unlock() }
        while true {
            if let hit = find(ticks) { return hit }
            guard failure == nil, condition.wait(until: deadline) else { return find(ticks) }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sb.isValid,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let raw = info[.status] as? Int, let status = SCFrameStatus(rawValue: raw), status == .complete || status == .idle,
              let shown = info[.displayTime] as? UInt64 else { return }
        let time = Clock.ms(absoluteTicks: shown)
        condition.lock()
        defer { condition.unlock() }
        var hash: UInt64?
        if status == .complete, let buffer = sb.imageBuffer {
            hash = Self.hash(buffer, region).value
            latest = (buffer, time)
            if hash != ticks.last(where: { $0.hash != nil })?.hash { changedMs = time }
        }
        ticks.append(FrameTick(timeMs: time, hash: hash))
        condition.broadcast()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        condition.lock()
        defer { condition.unlock() }
        failure = error.localizedDescription
        condition.broadcast()
    }

    /// FNV-1a over 8-byte words of the region.
    private static func hash(_ buffer: CVPixelBuffer, _ region: CGRect) -> (value: UInt64, uniform: Bool) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let area = region.integral.intersection(CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)))
        guard let base = CVPixelBufferGetBaseAddress(buffer), area.width >= 2, area.height >= 1 else { return (0, true) }
        let stride = CVPixelBufferGetBytesPerRow(buffer), words = Int(area.width) / 2
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        let first = (base + Int(area.minY) * stride + Int(area.minX) * 4).loadUnaligned(as: UInt64.self)
        var different: UInt64 = UInt64(UInt32(truncatingIfNeeded: first) ^ UInt32(truncatingIfNeeded: first >> 32))
        for y in Int(area.minY)..<Int(area.maxY) {
            let row = base + y * stride + Int(area.minX) * 4
            for x in 0..<words {
                let word = row.loadUnaligned(fromByteOffset: x * 8, as: UInt64.self)
                hash = (hash ^ word) &* 0x100_0000_01b3
                different |= word ^ first
            }
        }
        return (hash, different == 0)
    }
}

/// A PNG of a rating frame: one window as the screen shows it: the display's own pixels cropped to the window's frame. The window's material
/// (system glass) takes what is behind it, the backdrop `Backdrop` shows. A window over the frame (the menu bar, a banner, another
/// window) fails it, judged after the capture.
func snapFrame(_ window: Desktop.Window, to file: URL) throws {
    let display = CGDisplayBounds(CGMainDisplayID())
    let image: CGImage = try blocking {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let shown = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { throw LabError.notRun("no main display to capture") }
        let filter = SCContentFilter(display: shown, excludingWindows: [])
        let scale = CGFloat(filter.pointPixelScale)
        let cfg = SCStreamConfiguration()
        cfg.width = Int(display.width * scale)
        cfg.height = Int(display.height * scale)
        cfg.showsCursor = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
    }
    let windows = Desktop.onScreen()
    guard let arm = windows.first(where: { $0.id == window.id }) else { throw LabError.failed("the window to snap is gone") }
    if let cover = Cover.over(arm, in: windows, ownPID: ProcessInfo.processInfo.processIdentifier, display: display) {
        throw LabError.failed("\(cover.owner) at \(cover.bounds) is over the window at \(arm.bounds), so the frame would show it")
    }
    // Pixels per point, per axis: the capture is the display at its own scale.
    let x = CGFloat(image.width) / display.width, y = CGFloat(image.height) / display.height
    let local = window.bounds.offsetBy(dx: -display.minX, dy: -display.minY)
    let pixels = CGRect(x: local.minX * x, y: local.minY * y, width: local.width * x, height: local.height * y).integral
    guard let cropped = image.cropping(to: pixels) else { throw LabError.failed("the window's frame \(window.bounds) is outside the display") }
    try writePNG(cropped, to: file)
}

func writePNG(_ image: CGImage, to file: URL) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw LabError.failed("no PNG of the window") }
    try png.write(to: file)
}

/// A PNG of one window at its own scale, without its shadow: the window's material has nothing behind it. Scenario snaps use it.
func snapWindowAlone(_ id: CGWindowID, to file: URL) throws {
    let image: CGImage = try blocking {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == id }) else { throw LabError.failed("the window to snap is gone") }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let cfg = SCStreamConfiguration()
        cfg.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        cfg.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        cfg.showsCursor = false
        cfg.ignoreShadowsSingleWindow = true
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg)
    }
    try writePNG(image, to: file)
}
