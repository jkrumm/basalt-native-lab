import CoreGraphics
import Foundation
import LabdriveCore

/// Drives one scenario on one arm and reads its KPIs.
final class Runner {
    private let request: RunRequest
    private let app: URL
    private let out: URL
    private let sampler: Sampler
    private let posts: SignpostLog
    private let display = DisplayStream()

    private var arm: ArmProcess?
    private var window: Desktop.Window?
    private var watcher: Process?
    private var baseline: URL?
    private var resetNext = false
    /// The screen last launched or gone to: a start on Photos is confirmed by its thumbnails.
    private var screen: Screen?
    /// The op `wait_ready` waits on: launch or the click of goto.
    private var asked = 0.0
    private var startEnd: Double?
    private var result = RunResult()

    private var usageFile: URL { out.appendingPathComponent(request.id + ".usage.jsonl") }

    /// Runs the scenario; files of the run go to `out` under the request's id.
    static func run(_ request: RunRequest, app: URL, out: URL, sampler: Sampler) throws -> RunResult {
        try Desktop.preflight()
        if let problem = request.arm.problem { throw LabError.notRun(problem) }
        let missing = request.arm.missingTargets(for: request.scenario)
        guard missing.isEmpty else { throw LabError.notRun("arm.toml of \(request.arm.id) places no target \(missing.joined(separator: ", "))") }
        _ = try ArmProcess.executable(of: app)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        try ArmProcess.quitRunning(bundleID: request.arm.bundleID)
        let runner = try Runner(request, app, out, sampler)
        defer { runner.finish() }
        try runner.display.start()
        for (i, step) in request.scenario.steps.enumerated() {
            do { try runner.perform(step) } catch let e as LabError {
                let place = "step \(i + 1) (\(step.op.name)): "
                switch e {
                case .failed(let why): throw LabError.failed(place + why)
                case .notRun(let why): throw LabError.notRun(place + why)
                case .usage, .short: throw e
                }
            }
        }
        return runner.result
    }

    private init(_ request: RunRequest, _ app: URL, _ out: URL, _ sampler: Sampler) throws {
        self.request = request
        self.app = app
        self.out = out
        self.sampler = sampler
        posts = SignpostLog(url: out.appendingPathComponent(request.id + ".signposts.jsonl"))
    }

    private func finish() {
        watcher?.terminate()
        watcher?.waitUntilExit()
        arm?.quit()
        display.stop()
    }

    private func perform(_ step: Step) throws {
        switch step.op {
        case .reset: resetNext = true
        case .launch(let screen): try launch(screen)
        case .goto(let screen):
            let nav = try aim(.named("nav." + screen.rawValue))
            self.screen = screen
            asked = try Input.click(nav, clicks: 1, on: try pid())
        case .waitReady(let timeoutS): try waitReady(timeoutS, step.kpis)
        case .settle(let seconds): try settle(seconds, step.kpis)
        case .wheel(let wheel): try scroll(wheel, step.kpis)
        case .key(let key, let count, let reaction):
            for _ in 0..<count { try react(reaction, "the key", step.kpis) { try Input.key(key) } }
        case .click(let places, let clicks, let count, let reaction):
            for place in (0..<count).flatMap({ _ in places }) {
                let point = try aim(place)
                try react(reaction, "the click on \(place.label)", step.kpis) { try Input.click(point, clicks: clicks, on: try pid()) }
            }
        case .drag(let from, let to, let count, let reaction):
            for _ in 0..<count {
                let start = try aim(from), end = try point(to)
                try react(reaction, "the drag to \(to.label)", step.kpis) { try Input.drag(from: start, to: end, on: try pid()) }
                Clock.sleep(ms: 400)
            }
        case .type(let text, let intervalMs, let reaction): try type(text, intervalMs, reaction, step.kpis)
        case .snap(let name):
            let file = out.appendingPathComponent("\(request.id)-\(name).png")
            // A rating frame (Snap) is the display over its backdrop; a scenario's snap keeps the window alone, as it always did.
            if request.frame != nil { try snapFrame(try front(), to: file) } else { try snapWindowAlone(try front().id, to: file) }
        }
    }

    // MARK: launch and readiness

    private var needsUsage: Bool {
        request.scenario == .footprint || request.scenario.steps.contains { $0.op.name == "settle" && !$0.kpis.isEmpty }
    }

    private func launch(_ screen: Screen) throws {
        if needsUsage, request.arm.family == .wry {
            let file = out.appendingPathComponent(request.id + ".baseline.json")
            try sampler.baseline(out: file)
            baseline = file
        }
        self.screen = screen
        var arguments = ["--lab-goto", screen.rawValue]
        if resetNext { arguments.append("--lab-reset") }
        if let control = request.control { arguments += ["--lab-control", control.rawValue] }
        try posts.reset()
        let started = try ArmProcess(app: app, arguments: arguments, environment: posts.environment, log: out.appendingPathComponent(request.id + ".arm.log"))
        arm = started
        asked = started.execMs
        if needsUsage, let family = request.arm.family { watcher = try sampler.watch(pid: started.pid, family: family, baseline: baseline, out: usageFile) }
    }

    private func waitReady(_ timeoutS: Double, _ kpis: [String]) throws {
        guard let arm else { throw LabError.failed("nothing launched") }
        let deadline = Clock.now() + timeoutS * 1000
        var ready: Double?
        while ready == nil {
            guard arm.isRunning else { throw LabError.failed("the arm exited, see \(request.id).arm.log") }
            guard Clock.now() < deadline else { throw LabError.failed("no lab.ready signpost in \(timeoutS) s; \(missedReady(arm.pid))") }
            ready = try posts.wait("lab.ready", after: asked, ms: 25)
            // The starting terminal may take the front back before the arm has a window.
            Desktop.leaveFront(launching: false)
            if Desktop.mainWindow(of: arm.pid) != nil, !Desktop.isFront(arm.pid) { Desktop.bringToFront(arm.pid) }
        }
        // The capture runs since before the exec, so this is the refresh that showed the ready screen or the one after it.
        guard let ready, let shown = display.wait(ms: 2000, { Frames.firstRefresh($0, atOrAfter: ready) }) else {
            throw LabError.failed("the display showed no frame after lab.ready")
        }
        var readyImage: CGImage?
        let confirmed = try confirmGrid(since: shown, keeping: &readyImage)
        // A start that needs no grid ends on the frame shown now; the stream keeps its latest only.
        if request.readyFrame, readyImage == nil { readyImage = display.latestImage() }
        let w = try front()
        window = w
        guard display.bounds.contains(w.bounds) else { throw LabError.failed("the window \(w.bounds) leaves the main display") }
        display.watch(w.bounds)
        guard !display.isBlank else { throw LabError.failed("the window is blank after lab.ready") }
        if request.readyFrame {
            guard let cropped = readyImage?.cropping(to: w.bounds.offsetBy(dx: -display.bounds.minX, dy: -display.bounds.minY).integral) else {
                throw LabError.failed("no frame at lab.ready to keep")
            }
            try writePNG(cropped, to: out.appendingPathComponent(request.id + "-ready.png"))
        }
        result.window = [w.bounds.width, w.bounds.height]
        if confirmed > shown { result.notes.append("the grid showed \(rounded(confirmed - ready)) ms after lab.ready") }
        for kpi in kpis {
            startEnd = confirmed
            result.readings.append(Reading(kpi: kpi, unit: "ms", samples: [rounded(confirmed - arm.execMs)]))
        }
    }

    /// A start on Photos ends on a frame that shows thumbnails: `lab.ready` says the frame has gone out, and the display
    /// can be some refreshes behind it. `shown` for another screen, a hello twin and an arm that places no grid.
    private func confirmGrid(since shown: Double, keeping image: inout CGImage?) throws -> Double {
        guard screen == .photos, request.arm.helloOf == nil, let grid = request.arm.targets["photos.grid"], let arm else { return shown }
        let deadline = Clock.now() + 3000
        var most = 0.0, covered = ""
        while Clock.now() < deadline {
            // An arm may post before its window is in front, and another app's window over the grid reads as painted.
            if !Desktop.isFront(arm.pid) {
                Desktop.bringToFront(arm.pid)
            } else if let w = Desktop.mainWindow(of: arm.pid)?.bounds {
                let area = CGRect(x: w.minX + w.width * grid.x, y: w.minY + w.height * grid.y, width: w.width * grid.w, height: w.height * grid.h)
                if let frame = display.sample(area, keeps: { request.readyFrame && Frames.offColourShare($0) >= Frames.gridShown }) {
                    let share = Frames.offColourShare(frame.pixels)
                    most = max(most, share)
                    if share >= Frames.gridShown {
                        // Asked only of a frame that would count, so it costs the ones before nothing.
                        do {
                            for x in [0.1, 0.5, 0.9] {
                                for y in [0.1, 0.5, 0.9] {
                                    try Desktop.clear(CGPoint(x: area.minX + area.width * x, y: area.minY + area.height * y), for: arm.pid)
                                }
                            }
                            image = frame.image
                            return max(shown, frame.timeMs)
                        } catch { covered = ", \(error)" }
                    }
                }
            }
            Clock.sleep(ms: 2)
        }
        throw LabError.failed("photos.grid showed no thumbnails within 3 s of lab.ready, \(rounded(most * 100)) % of it painted at most\(covered)")
    }

    /// What tells apart an arm that never posted (its log, its window) from a post the stream did not deliver.
    private func missedReady(_ pid: pid_t) -> String {
        let seen = posts.report()
        guard let w = Desktop.mainWindow(of: pid) else { return "\(seen); no window" }
        let name = "\(request.id)-no-ready.png"
        do { try snapWindowAlone(w.id, to: out.appendingPathComponent(name)) } catch { return "\(seen); no snapshot: \(error)" }
        return "\(seen); window in \(name)"
    }

    private func pid() throws -> pid_t {
        guard let arm else { throw LabError.failed("nothing launched") }
        return arm.pid
    }

    /// The arm's window, after making sure input goes to it: events never reach another app.
    private func front() throws -> Desktop.Window {
        guard let arm, arm.isRunning else { throw LabError.failed("the arm exited, see \(request.id).arm.log") }
        try Desktop.promptCheck()
        let deadline = Clock.now() + 2000
        while true {
            if Desktop.isFront(arm.pid), let w = Desktop.mainWindow(of: arm.pid) { return w }
            guard Clock.now() < deadline else { break }
            Desktop.bringToFront(arm.pid)
            Clock.sleep(ms: 50)
        }
        if let problem = Desktop.problem() { throw LabError.notRun("session: \(problem)") }
        throw LabError.failed("the arm's window is not frontmost, \(Desktop.frontName()) is")
    }

    // MARK: places

    private func rect(_ place: Location) throws -> CGRect {
        guard let w = window?.bounds else { throw LabError.failed("no window yet") }
        let r = try request.arm.region(place)
        return CGRect(x: w.minX + w.width * r.x, y: w.minY + w.height * r.y, width: w.width * r.w, height: w.height * r.h)
    }

    private func point(_ place: Location) throws -> CGPoint {
        let r = try rect(place)
        return CGPoint(x: r.midX, y: r.midY)
    }

    /// Brings the arm to the front and the pointer over a place, so hover effects are over before the op.
    private func aim(_ place: Location) throws -> CGPoint {
        window = try front()
        let p = try point(place)
        if let w = window?.bounds { display.watch(w) }
        try Input.move(to: p, on: try pid())
        Clock.sleep(ms: 100)
        // A window that still animates (its opening, a transition) would pass for the reaction to the next input.
        let deadline = Clock.now() + 2000
        while Clock.now() - display.lastChangeMs < 50, Clock.now() < deadline { Clock.sleep(ms: 10) }
        window = try front()
        let settled = try point(place)
        if settled != p {
            try Input.move(to: settled, on: try pid())
            Clock.sleep(ms: 100)
        }
        return settled
    }

    /// A point target watches the whole window.
    private func watch(_ place: Location) throws {
        guard let w = window?.bounds else { throw LabError.failed("no window yet") }
        display.watch(try request.arm.region(place).isPoint ? w : rect(place))
    }

    // MARK: input and its reaction

    /// Posts an input and, when a change is expected, waits for the first frame with it.
    private func react(_ reaction: Reaction, _ what: String, _ kpis: [String], _ post: () throws -> Double) throws {
        window = try front()
        guard reaction.expected else {
            _ = try post()
            return
        }
        try watch(reaction.watch)
        let before = reaction.dismisses ? display.pixels() : []
        let posted = try post()
        if reaction.dismisses {
            var share = 0.0
            let left: Bool? = display.wait(ms: reaction.timeoutMs) { _ in
                share = Frames.changedShare(before, display.shownPixels())
                return share >= Frames.dismissShare ? true : nil
            }
            guard left != nil else {
                throw LabError.failed("\(what) left the palette or sheet on screen: \(String(format: "%.2f", share * 100)) % of the watched pixels changed in \(Int(reaction.timeoutMs)) ms")
            }
        }
        guard let changed = display.wait(ms: reaction.timeoutMs, { Frames.firstChange($0, after: posted) }) else {
            throw LabError.failed("no change on screen in \(Int(reaction.timeoutMs)) ms after \(what)")
        }
        if kpis.contains("tti"), let startEnd { result.readings.append(Reading(kpi: "tti", unit: "ms", samples: [rounded(changed - startEnd)])) }
        Clock.sleep(ms: 100)
    }

    private func type(_ text: String, _ intervalMs: Double, _ reaction: Reaction, _ kpis: [String]) throws {
        window = try front()
        try watch(reaction.watch)
        var samples: [Double] = []
        for (i, c) in text.enumerated() {
            let pid = try pid()
            let lost = { (taker: String) in "the arm lost the front to \(taker) while typing" }
            try Desktop.holdFront(pid, lost: lost)
            let posted = try Input.key(KeyCombo(typing: c))
            guard let changed = display.wait(ms: reaction.timeoutMs, { Frames.firstChange($0, after: posted) }) else {
                // The key may have gone to whatever took the front after the check above.
                try Desktop.holdFront(pid, lost: lost)
                throw LabError.failed("character \(i + 1) of \(text.count) changed nothing in \(Int(reaction.timeoutMs)) ms; \(unchanged(since: posted, step: i + 1))")
            }
            samples.append(rounded(changed - posted))
            // The spread walks the keys over the phases of a refresh; a fixed interval would sample one phase 50 times.
            Clock.sleep(until: posted + intervalMs + Double(i * 7 % 17))
        }
        for kpi in kpis { result.readings.append(Reading(kpi: kpi, unit: "ms", samples: samples)) }
    }

    /// What tells apart a dropped key (the window in the picture lacks the character) from a frame watch that missed it
    /// (the picture has it): the frames the capture delivered since the key and the window as it is now.
    private func unchanged(since posted: Double, step: Int) -> String {
        let ticks = display.snapshot().filter { $0.timeMs > posted }
        let frames = "\(ticks.count) frames since the key, \(ticks.filter { $0.hash != nil }.count) with content"
        guard let window else { return "\(frames); no window" }
        let name = "\(request.id)-character-\(step).png"
        do { try snapWindowAlone(window.id, to: out.appendingPathComponent(name)) } catch { return "\(frames); no snapshot: \(error)" }
        return "\(frames); window in \(name)"
    }

    // MARK: motion

    /// Wheel events at 240 Hz, twice the fastest refresh, so an arm that keeps up has something new for every frame.
    private func scroll(_ wheel: Wheel, _ kpis: [String]) throws {
        let at = try aim(wheel.target)
        try watch(wheel.target)
        let start = Clock.now(), period = 1000.0 / 240
        var due = start, last = start, carry = 0.0, lastCheck = start
        var phase = Input.WheelPhase.began
        // How far the wheel had turned at the last change on screen, and the longest the screen stood before moving on.
        var turned = 0.0, turnedAtChange = 0.0, changed = display.lastChangeMs, longestStill = 0.0
        while Clock.now() - start < wheel.seconds * 1000 {
            due += period
            Clock.sleep(until: due)
            let now = Clock.now()
            carry += wheel.speed(at: (now - start) / 1000) * (now - last) / 1000
            last = now
            let points = carry.rounded(.towardZero)
            carry -= points
            try Input.wheel(Int32(points), at: at, phase: phase, on: try pid())
            phase = .changed
            turned += points
            let latest = display.lastChangeMs
            if latest != changed {
                if changed > start { longestStill = max(longestStill, latest - changed) }
                changed = latest
                turnedAtChange = turned
            }
            if now - lastCheck > 1000 {
                lastCheck = now
                try Desktop.holdFront(try pid()) { "the arm lost the front to \($0) while scrolling" }
            }
            // A lazy document can stand for over a second while it lays out the next part: one second ended s11 mid-book.
            if wheel.untilEnd, now - start > 1500, now - latest > 3000 { break }
        }
        let end = Clock.now()
        try Input.wheel(0, at: at, phase: .ended, on: try pid())
        if wheel.untilEnd, end - start >= wheel.seconds * 1000 { throw LabError.failed("the end was not reached in \(Int(wheel.seconds)) s") }
        if wheel.untilEnd {
            result.notes.append(
                "wheel on \(wheel.target.label) to the end: \(Int(turnedAtChange)) pt in \(Int((changed - start) / 1000)) s, longest still \(Int(longestStill)) ms")
        }
        Clock.sleep(ms: 100)   // the last frames are still on their way
        guard let stats = Frames.scroll(display.snapshot(), from: start, to: end, refreshMs: display.refreshMs) else {
            throw LabError.failed("nothing moved during the scroll")
        }
        guard !kpis.isEmpty else { return }
        result.scroll = stats
        result.stalls = try posts.count("lab.stall", from: start, to: end)
        for kpi in kpis {
            result.readings.append(kpi == "hitch-ratio"
                ? Reading(kpi: kpi, unit: "ms/s", samples: [rounded(stats.hitchRatio)])
                : Reading(kpi: kpi, unit: "ms", samples: stats.intervals.map(rounded)))
        }
    }

    // MARK: memory and CPU

    private func settle(_ seconds: Double, _ kpis: [String]) throws {
        let start = Clock.now()
        Clock.sleep(ms: seconds * 1000)
        _ = try front()
        guard watcher != nil else { return }
        guard let usage = Usage(jsonl: (try? String(contentsOf: usageFile, encoding: .utf8)) ?? "", from: start, to: Clock.now()) else {
            if kpis.isEmpty { return }
            throw LabError.failed("the sampler wrote no readings")
        }
        result.footprintMiB = usage.footprintMiB
        for kpi in kpis {
            switch kpi {
            case "idle-cpu": result.readings.append(Reading(kpi: kpi, unit: "%", samples: [rounded(usage.cpuPercent)]))
            case "idle-mem": result.readings.append(Reading(kpi: kpi, unit: "MiB", samples: [usage.footprintMiB]))
            case "mem-10k": result.readings.append(Reading(kpi: kpi, unit: "MiB", samples: [usage.footprintMiB, usage.peakMiB], value: usage.footprintMiB))
            default:
                guard let idle = request.idleMiB else {
                    result.notes.append("mem-retained is footprint minus idle-mem: pass --idle-mem")
                    continue
                }
                result.readings.append(Reading(kpi: kpi, unit: "MiB", samples: [rounded(usage.footprintMiB - idle)]))
            }
        }
    }

    private func rounded(_ x: Double) -> Double { (x * 1000).rounded() / 1000 }
}

extension Location {
    var label: String {
        switch self {
        case .named(let name): name
        case .fixed(let r): "[\(r.x), \(r.y)]"
        }
    }
}
