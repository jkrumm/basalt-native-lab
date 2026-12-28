import AppKit
import os

// The instrument's test window. With LAB_STALL=1 a bar moves on every refresh and the main thread blocks 40 ms every 60
// frames, each block logged. Otherwise it is a tiny arm on the port: stripes that scroll, a card that takes keys.

setvbuf(stdout, nil, _IOLBF, 0)

let stallMs = 40.0, stallEvery = 60
let log = OSLog(subsystem: "com.jkrumm.basaltlab", category: "lab")

func argument(_ flag: String) -> String? {
    let all = CommandLine.arguments
    guard let i = all.firstIndex(of: flag), i + 1 < all.count else { return nil }
    return all[i + 1]
}

func nowMs() -> Double {
    var tb = mach_timebase_info_data_t()
    mach_timebase_info(&tb)
    return Double(mach_continuous_time()) * Double(tb.numer) / Double(tb.denom) / 1_000_000
}

/// The port's file of signposts, as every arm writes it under labdrive.
func post(_ name: StaticString) {
    os_signpost(.event, log: log, name: name)
    let t = nowMs()
    guard let path = ProcessInfo.processInfo.environment["LAB_SIGNPOSTS"] else { return }
    guard let file = FileHandle(forWritingAtPath: path) else { return print("cannot open \(path)") }
    defer { try? file.close() }
    do {
        try file.seekToEnd()
        try file.write(contentsOf: Data("{\"signpost\":\"\(name)\",\"t\":\(String(format: "%.1f", t))}\n".utf8))
    } catch { print("stamps: \(error)") }
}

final class Canvas: NSView {
    let moves = ProcessInfo.processInfo.environment["LAB_STALL"] == "1"
    let control = argument("--lab-control")
    var screen = argument("--lab-goto") ?? "photos"
    private var frameCount = 0, stalls = 0, wheel = 0.0, offset = 0.0, typed = 0, picked = 0
    private var ballast: [UInt8] = []

    override var acceptsFirstResponder: Bool { true }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func begin() {
        if control == "ballast" { ballast = [UInt8](repeating: 0xA5, count: 200 << 20) }
        let link = displayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        ready()
    }

    private func ready() {
        needsDisplay = true
        DispatchQueue.main.async { post("lab.ready") }
    }

    @objc private func tick(_ link: CADisplayLink) {
        frameCount += 1
        // The block comes before this frame's update, so this frame is the late one.
        if moves || control == "stall", frameCount % stallEvery == 0 {
            stalls += 1
            let start = nowMs()
            while nowMs() - start < stallMs {}
            post("lab.stall")
            print("stall n=\(stalls) mct_ms=\(String(format: "%.3f", start))")
        }
        if moves { needsDisplay = true }
        if wheel != 0 {
            let end = 1_300_000.0   // about 200 s of the full pass: longer than any timed fling
            let next = min(max(offset + wheel, 0), end)
            wheel = 0
            if next != offset { offset = next; needsDisplay = true }
        }
    }

    override func draw(_ dirty: NSRect) {
        NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
        bounds.fill()
        NSColor.systemOrange.setFill()
        if moves {
            NSRect(x: Double(frameCount % 240) / 240 * (bounds.width - 48), y: 40, width: 48, height: 80).fill()
        } else if screen == "photos" {
            // stripes of different widths: no scroll distance shows the same picture twice in a row
            let first = Int(offset / 40)
            for i in first...(first + Int(bounds.height / 40) + 1) {
                // two colours, wide and tall: photos.grid must read as shown, and one colour alone would be its most common
                (i % 2 == 0 ? NSColor.systemOrange : NSColor.systemBlue).setFill()
                NSRect(x: 0, y: Double(i) * 40 - offset, width: bounds.width * (0.25 + Double((i * 37) % 100) / 700), height: 32).fill()
            }
            NSRect(x: bounds.width - 60, y: 10, width: Double(picked % 40) + 5, height: 10).fill()
        } else {
            NSRect(x: 20, y: 20, width: 10 + typed * 4, height: 40).fill()
            NSRect(x: 20, y: 80, width: 10 + picked * 4, height: 40).fill()
        }
    }

    private func react(_ change: @escaping () -> Void) {
        let delay = control == "input-delay" ? 0.05 : 0
        let work = { [self] in
            change()
            needsDisplay = true
        }
        if delay == 0 { work() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) }
    }

    override func scrollWheel(with event: NSEvent) { wheel -= event.scrollingDeltaY }

    override func keyDown(with event: NSEvent) { react { self.typed += 1 } }

    override func mouseDown(with event: NSEvent) {
        let at = convert(event.locationInWindow, from: nil)
        print("click x=\(Int(at.x)) y=\(Int(at.y))")
        if at.y > bounds.height - 40 {
            screen = ["photos", "board", "reader", "theme"][min(3, Int(at.x / (bounds.width / 4)))]
            ready()
        } else {
            react { self.picked += 1 }
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    let window = NSWindow(contentRect: NSRect(x: 80, y: 80, width: 1280, height: 800), styleMask: [.titled, .closable], backing: .buffered, defer: false)
    let canvas = Canvas(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        window.title = "StallWindow"
        window.contentView = canvas
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
        NSApp.activate(ignoringOtherApps: true)
        canvas.begin()
    }
}

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.run()
