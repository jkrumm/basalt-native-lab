import AppKit
import ApplicationServices
import QuartzCore

setvbuf(stdout, nil, _IOLBF, 0)
let opts = Options.parse(CommandLine.arguments)

final class Probe: NSObject, NSApplicationDelegate {
    let opts: Options
    let window: NSWindow
    let view: ProbeView
    var link: CADisplayLink?
    var logFile: FileHandle?

    // counters, main thread only
    var frame = 0
    var stalls = 0
    var lastSecFrames = 0
    var lastSecAt = 0.0
    var secs = 0
    var lockedSecs = 0, visibleSecs = 0, sampled = 0
    var onConsoleSecs = 0
    var hzSamples: [Double] = []
    var occlusion = "occluded"
    let events = EventsProbe()
    let capture = CaptureProbe()
    var captureTask: Task<Void, Never>?
    var activity: NSObjectProtocol?

    init(opts: Options) {
        self.opts = opts
        let rect = NSRect(x: 80, y: 80, width: 640, height: 360)
        window = NSWindow(contentRect: rect, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        view = ProbeView(frame: NSRect(origin: .zero, size: rect.size))
        window.contentView = view
        window.title = "Basalt Lab session probe"
        super.init()
    }

    func out(_ line: String) {
        print(line)
        logFile?.write(Data((line + "\n").utf8))
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if let path = opts.log {
            FileManager.default.createFile(atPath: path, contents: nil)
            logFile = FileHandle(forWritingAtPath: path)
        }
        // App Nap would throttle the sampler timer; the display link is the thing under test, not the timer.
        // .userInitiated also defers idle system sleep for the run (documented in docs/spikes/session.md).
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "session probe")
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)
        NSApp.activate(ignoringOtherApps: true)
        NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [unowned self] _ in
            occlusion = window.occlusionState.contains(.visible) ? "visible" : "occluded"
        }
        occlusion = window.occlusionState.contains(.visible) ? "visible" : "occluded"

        let l = view.displayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l

        let screen = NSScreen.main
        let bundled = Bundle.main.bundleIdentifier ?? "none"
        out("# probe pid=\(getpid()) bundle_id=\(bundled) os=\(ProcessInfo.processInfo.operatingSystemVersionString.replacingOccurrences(of: " ", with: "_")) screen=\(Int(screen?.frame.width ?? 0))x\(Int(screen?.frame.height ?? 0)) scale=\(screen?.backingScaleFactor ?? 0) max_fps=\(screen?.maximumFramesPerSecond ?? 0) screens=\(NSScreen.screens.count)")
        out("# grants ax_trusted=\(AXIsProcessTrusted()) post_event=\(CGPreflightPostEventAccess()) screen_capture=\(CGPreflightScreenCaptureAccess())")
        out("# flags events=\(opts.events) capture=\(opts.capture) stall=\(opts.stall) duration=\(opts.duration)")

        lastSecAt = nowMs()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [unowned self] _ in second() }
    }

    @objc func tick(_ l: CADisplayLink) {
        frame += 1
        // The block comes before this frame's update, so the frame's commit is the late one.
        if opts.stall, Double(secs) < opts.stallSecs, frame % 60 == 0 {
            stalls += 1
            let t0 = nowMs()
            while nowMs() - t0 < 40 {}
            out("stall n=\(stalls) mct_ms=\(String(format: "%.3f", t0)) dur_ms=\(String(format: "%.1f", nowMs() - t0))")
        }
        view.draw(frame: frame)
    }

    func second() {
        secs += 1
        let now = nowMs()
        let hz = Double(frame - lastSecFrames) / ((now - lastSecAt) / 1000)
        lastSecFrames = frame
        lastSecAt = now
        let st = readSessionState()
        occlusion = window.occlusionState.contains(.visible) ? "visible" : "occluded"
        if secs > 2 {   // two seconds of start-up are not sampled
            sampled += 1
            if st.locked { lockedSecs += 1 }
            if st.onConsole { onConsoleSecs += 1 }
            if occlusion == "visible" { visibleSecs += 1 }
            hzSamples.append(hz)
        }
        out("t=\(secs) locked=\(st.locked ? 1 : 0) session=\(st.hasSession ? 1 : 0) onconsole=\(st.onConsole ? 1 : 0) occlusion=\(occlusion) displaylink_hz=\(String(format: "%.1f", hz)) frames=\(frame) stalls=\(stalls) keys=\(view.keyCount) clicks=\(view.clickCount) active=\(NSApp.isActive ? 1 : 0)")

        if opts.events, Double(secs) == opts.eventsAt.rounded() {
            events.run(view: view, window: window, tap: opts.eventsTap, pid: getpid())
        }
        if opts.capture, Double(secs) == opts.captureAt.rounded() {
            let id = CGWindowID(window.windowNumber), size = window.contentView?.bounds.size ?? .zero, scale = window.backingScaleFactor
            captureTask = Task { await capture.run(windowID: id, size: size, scale: scale, seconds: opts.captureSecs) }
        }
        if Double(secs) >= opts.duration { finish() }
    }

    func median(_ a: [Double]) -> Double {
        let s = a.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    func finish() {
        let n = sampled
        let lockedLine = "locked=\(lockedSecs == 0 ? "no" : "yes") locked_s=\(lockedSecs) of=\(n) onconsole_s=\(onConsoleSecs)"
        let occLine = "occlusion=\(visibleSecs == n && n > 0 ? "visible" : "occluded") visible_s=\(visibleSecs) of=\(n)"
        let sorted = hzSamples.sorted()
        let p5 = sorted.isEmpty ? 0 : sorted[Int(Double(sorted.count - 1) * 0.05)]
        let hzLine = String(format: "displaylink_hz=%.1f min=%.1f p5=%.1f", median(hzSamples), sorted.first ?? 0, p5)
        let evLine: String
        if opts.events {
            evLine = "events=\(view.keyCount + view.clickCount)/100 key=\(view.keyCount)/50 click=\(view.clickCount)/50 tap=\(opts.eventsTap) posted=\(events.posted) ax_trusted=\(AXIsProcessTrusted()) post_event=\(CGPreflightPostEventAccess())"
        } else { evLine = "events=skipped" }
        let capLine = opts.capture ? capture.summary : "capture=skipped"
        let stallLine = opts.stall ? "stalls_logged=\(stalls)" : "stalls_logged=0"
        for l in [lockedLine, occLine, hzLine, evLine, capLine, stallLine] { out(l) }
        try? logFile?.close()
        exit(0)
    }
}

let app = NSApplication.shared
let probe = Probe(opts: opts)
app.delegate = probe
app.run()
