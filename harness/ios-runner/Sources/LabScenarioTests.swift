import Darwin
import XCTest

// The iPhone runner (docs/PROTOCOL.md section 4): one UI-test bundle that launches any installed arm by bundle id and plays a
// scenario file against it. The scenario's ops are the shared vocabulary of spec/scenarios (see harness/ios-runner/AGENTS.md).
// Input comes from the environment xcodebuild forwards (TEST_RUNNER_<NAME> on the host is <NAME> here):
//   LAB_BUNDLE_ID     the arm's bundle id (or any installed app's, for the self-test)
//   LAB_SCENARIO      the scenario JSON itself (the bundle runs on the phone and cannot read a host path)
//   LAB_CONTROL       optional: stall | ballast | input-delay, passed as --lab-control
//   LAB_ATTACH_WAIT   optional seconds to hold after launch, so a recorder can attach before the first op

struct Scenario: Decodable {
    struct Launch: Decodable {
        var reset: Bool?
        var goto: String?
        var args: [String]?
    }

    var id: String?
    var launch: Launch?
    var ops: [Op]
}

struct Op: Decodable {
    var op: String
    var x: Double?
    var y: Double?
    var from: [Double]?
    var to: [Double]?
    var ms: Int?
    var dir: String?
    var velocity: Double?
    var n: Int?
    var ops: [Op]?
    var text: String?
    var name: String?
    var timeout_s: Double?
    var seconds: Double?
    var until: String?
    var floor: Double?
    var pulse_s: Double?
    var clicks: Int?
    var hold_ms: Int?
    var interval_ms: Int?
    var key: String?
    var modifiers: [String]?
    var expect: String?
    var via: String?
}

func nowMs() -> Double {
    var base = mach_timebase_info_data_t()
    mach_timebase_info(&base)
    return Double(mach_continuous_time()) * Double(base.numer) / Double(base.denom) / 1e6
}

final class LabScenarioTests: XCTestCase {
    private var app: XCUIApplication!
    private var done: [[String: Any]] = []
    private var marks: [String: Double] = [:]
    private var swipes = 0

    func testScenario() throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        let bundle = try XCTUnwrap(env["LAB_BUNDLE_ID"], "LAB_BUNDLE_ID is not set")
        let text = try XCTUnwrap(env["LAB_SCENARIO"], "LAB_SCENARIO is not set")
        let scenario = try JSONDecoder().decode(Scenario.self, from: Data(text.utf8))

        app = XCUIApplication(bundleIdentifier: bundle)
        var args = scenario.launch?.args ?? []
        if scenario.launch?.reset ?? true { args.append("--lab-reset") }
        if let goto = scenario.launch?.goto { args += ["--lab-goto", goto] }
        if let control = env["LAB_CONTROL"], !control.isEmpty { args += ["--lab-control", control] }
        app.launchArguments = args

        let launchStart = nowMs()
        app.launch()
        let launchEnd = nowMs()
        if let wait = Double(env["LAB_ATTACH_WAIT"] ?? ""), wait > 0 { Thread.sleep(forTimeInterval: wait) }

        for op in scenario.ops { try play(op) }

        let report: [String: Any] = [
            "scenario": scenario.id ?? "",
            "bundle": bundle,
            "control": env["LAB_CONTROL"] ?? "",
            "launch_ms": [launchStart, launchEnd],
            "swipes": swipes,
            "marks": marks,
            "ops": done,
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        attach(data, type: "public.json", name: "ops.json")
    }

    private func point(_ x: Double?, _ y: Double?) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: CGVector(dx: x ?? 0.5, dy: y ?? 0.5))
    }

    private func attach(_ data: Data, type: String, name: String) {
        let attachment = XCTAttachment(uniformTypeIdentifier: type, name: name, payload: data)
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A drag at a velocity in points per second, from and to window fractions.
    private func drag(from: [Double], to: [Double], velocity: Double, hold: Double = 0.02) {
        point(from[0], from[1]).press(
            forDuration: hold,
            thenDragTo: point(to[0], to[1]),
            withVelocity: XCUIGestureVelocity(rawValue: CGFloat(max(velocity, 1))),
            thenHoldForDuration: 0)
    }

    /// The app's pixels without the top and bottom strips, where the clock and the home indicator change on their own.
    private func pixels() throws -> Data {
        let image = try XCTUnwrap(app.screenshot().image.cgImage, "the screenshot has no image")
        let middle = CGRect(x: 0, y: 170, width: image.width, height: image.height - 340)
        let cropped = try XCTUnwrap(image.cropping(to: middle), "the screenshot is too small to crop")
        return try XCTUnwrap(UIImage(cgImage: cropped).pngData(), "the screenshot does not encode")
    }

    /// The upper half of the app below the clock, four bytes a pixel: a search sheet's field and results, and clear of
    /// the keyboard, which may leave without the sheet.
    private func upperPixels() throws -> [UInt32] {
        let image = try XCTUnwrap(app.screenshot().image.cgImage, "the screenshot has no image")
        let upper = CGRect(x: 0, y: 170, width: image.width, height: image.height / 2 - 170)
        let cropped = try XCTUnwrap(image.cropping(to: upper), "the screenshot is too small to crop")
        var pixels = [UInt32](repeating: 0, count: cropped.width * cropped.height)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress, width: cropped.width, height: cropped.height, bitsPerComponent: 8,
                bytesPerRow: cropped.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), "no bitmap")
            context.draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))
        }
        return pixels
    }

    /// `expect: "dismiss"`, as the Mac driver judges it (`Frames.dismissShare`): 2 % of the watched pixels differ.
    private func expectDismiss(from before: [UInt32]) throws {
        let deadline = nowMs() + 3000
        repeat {
            let now = try upperPixels()
            let changed = zip(before, now).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
            if now.count != before.count || changed * 50 >= before.count { return }
            Thread.sleep(forTimeInterval: 0.2)
        } while nowMs() < deadline
        XCTFail("the key left the search sheet on screen")
    }

    /// The phone's `wait_ready`: the bundle can read neither signposts nor the app's files, so ready is a screen that
    /// stands still for half a second.
    private func waitStill(timeout: Double) throws {
        let deadline = nowMs() + timeout * 1000
        var last = try pixels()
        while nowMs() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            let now = try pixels()
            if now == last { return }
            last = now
        }
        XCTFail("wait_ready: the screen did not stand still within \(timeout) s")
    }

    /// Upward swipes for `seconds`, each at the speed the cosine pulse between `velocity` and `floor` has as it starts (the
    /// Mac driver's `Wheel.speed`); `until: "end"` stops when a swipe changes nothing, and fails the test when
    /// `seconds` run out first: a short pass is not a full one. Only every fifth swipe is looked at: the second of settling and the two screenshots cost more than the swipe itself.
    private func wheel(_ op: Op) throws {
        let from = try XCTUnwrap(op.from, "wheel without from")
        let to = try XCTUnwrap(op.to, "wheel without to")
        let peak = try XCTUnwrap(op.velocity, "wheel without velocity")
        let floor = op.floor ?? peak
        let pulse = op.pulse_s ?? 2
        let seconds = try XCTUnwrap(op.seconds, "wheel without seconds")
        let toEnd = op.until == "end"
        var played = 0
        let start = nowMs()
        // Past the limit, a pass to the end gets one last looked-at swipe: it may have arrived since the last look.
        var last = false
        while !last {
            last = nowMs() - start >= seconds * 1000
            if last && !toEnd { break }
            played += 1
            let look = toEnd && (last || played.isMultiple(of: 5))
            // Both looks come a second after a swipe, or the fading scroll indicator tells them apart at the end.
            if look { Thread.sleep(forTimeInterval: 1) }
            let before = look ? try pixels() : Data()
            let phase = 2 * Double.pi * (nowMs() - start) / 1000 / pulse
            drag(from: from, to: to, velocity: (peak + floor) / 2 + (peak - floor) / 2 * cos(phase))
            swipes += 1
            if look {
                Thread.sleep(forTimeInterval: 1)
                if try pixels() == before { return }
            }
        }
        // Scripts/run.sh looks for these words in the log.
        if toEnd { XCTFail("wheel: the end was not reached within \(Int(seconds)) s") }
    }

    /// The app's CPU time over `ms` of standing still, by XCTest's own metric (XCTCPUMetric, read from the result bundle).
    /// XCTest runs the block once more than it counts and drops the first, so only the second waits: the settle stays as
    /// long as it was, and the returned window is that wait.
    private func measureCPU(ms: Int) -> (Double, Double) {
        let options = XCTMeasureOptions()
        options.iterationCount = 1
        var calls = 0
        var window = (0.0, 0.0)
        measure(metrics: [XCTCPUMetric(application: app)], options: options) {
            calls += 1
            if calls == 1 { return }
            window.0 = nowMs()
            Thread.sleep(forTimeInterval: Double(ms) / 1000)
            window.1 = nowMs()
        }
        return window
    }

    private func press(_ op: Op) throws {
        let named: [String: String] = [
            "return": XCUIKeyboardKey.return.rawValue,
            "escape": XCUIKeyboardKey.escape.rawValue,
            "tab": XCUIKeyboardKey.tab.rawValue,
            "space": XCUIKeyboardKey.space.rawValue,
            "delete": XCUIKeyboardKey.delete.rawValue,
            "up": XCUIKeyboardKey.upArrow.rawValue,
            "down": XCUIKeyboardKey.downArrow.rawValue,
            "left": XCUIKeyboardKey.leftArrow.rawValue,
            "right": XCUIKeyboardKey.rightArrow.rawValue,
        ]
        let flags: [String: XCUIElement.KeyModifierFlags] = [
            "cmd": .command, "shift": .shift, "alt": .option, "opt": .option, "ctrl": .control,
        ]
        let name = try XCTUnwrap(op.key, "key op without a key")
        let key = try XCTUnwrap(named[name] ?? (name.count == 1 ? name : nil), "unknown key \(name)")
        var held: XCUIElement.KeyModifierFlags = []
        for modifier in op.modifiers ?? [] { held.insert(try XCTUnwrap(flags[modifier], "unknown modifier \(modifier)")) }
        app.typeKey(key, modifierFlags: held)
    }

    private func play(_ op: Op) throws {
        if op.op == "repeat" {
            for _ in 0..<(op.n ?? 1) { for inner in op.ops ?? [] { try play(inner) } }
            return
        }
        let start = nowMs()
        switch op.op {
        case "wait":
            Thread.sleep(forTimeInterval: Double(op.ms ?? 0) / 1000)
        case "cpu":
            let window = measureCPU(ms: op.ms ?? 0)
            done.append(["op": op.op, "t0_ms": window.0, "t1_ms": window.1])
            return
        case "wait_ready":
            try waitStill(timeout: op.timeout_s ?? 30)
        case "tap":
            if op.clicks == 2 { point(op.x, op.y).doubleTap() } else { point(op.x, op.y).tap() }
        case "key":
            let before = op.expect == "dismiss" ? try upperPixels() : nil
            // The return the software keyboard sends, for an arm whose fields do not submit on a hardware Return.
            if op.via == "text" { app.typeText("\n") } else { try press(op) }
            if let before { try expectDismiss(from: before) }
        case "wheel":
            try wheel(op)
        case "press":
            point(op.x, op.y).press(forDuration: Double(op.ms ?? 500) / 1000)
        case "drag":
            let from = op.from ?? [0.5, 0.5]
            let to = op.to ?? [0.5, 0.5]
            let hold = op.hold_ms.map { Double($0) / 1000 } ?? 0.02
            if let speed = op.velocity {
                drag(from: from, to: to, velocity: speed, hold: hold)
            } else {
                let frame = app.frame
                let dx = (to[0] - from[0]) * Double(frame.width)
                let dy = (to[1] - from[1]) * Double(frame.height)
                let seconds = max(Double(op.ms ?? 400) / 1000, 0.05)
                drag(from: from, to: to, velocity: (dx * dx + dy * dy).squareRoot() / seconds, hold: hold)
            }
        case "swipe":
            let vectors: [String: ([Double], [Double])] = [
                "up": ([0.5, 0.75], [0.5, 0.25]),
                "down": ([0.5, 0.25], [0.5, 0.75]),
                "left": ([0.8, 0.5], [0.2, 0.5]),
                "right": ([0.2, 0.5], [0.8, 0.5]),
            ]
            let ends = try XCTUnwrap(vectors[op.dir ?? "up"], "swipe dir \(op.dir ?? "") is not up, down, left or right")
            drag(from: op.from ?? ends.0, to: op.to ?? ends.1, velocity: op.velocity ?? 1500)
            swipes += 1
        case "type":
            guard let interval = op.interval_ms else {
                app.typeText(op.text ?? "")
                break
            }
            var keys: [Double] = []
            for character in op.text ?? "" {
                let typed = nowMs()
                keys.append(typed)
                app.typeText(String(character))
                Thread.sleep(forTimeInterval: max(Double(interval) - (nowMs() - typed), 0) / 1000)
            }
            done.append(["op": op.op, "t0_ms": start, "t1_ms": nowMs(), "keys": keys])
            return
        case "snap":
            let shot = app.screenshot()
            attach(shot.pngRepresentation, type: "public.png", name: "frame-\(op.name ?? "snap").png")
        case "mark":
            marks[op.name ?? "mark"] = nowMs()
        default:
            XCTFail("unknown op \(op.op)")
        }
        done.append(["op": op.op, "t0_ms": start, "t1_ms": nowMs()])
    }
}
