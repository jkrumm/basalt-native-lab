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
    private func drag(from: [Double], to: [Double], velocity: Double) {
        point(from[0], from[1]).press(
            forDuration: 0.02,
            thenDragTo: point(to[0], to[1]),
            withVelocity: XCUIGestureVelocity(rawValue: CGFloat(max(velocity, 1))),
            thenHoldForDuration: 0)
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
        case "tap":
            point(op.x, op.y).tap()
        case "press":
            point(op.x, op.y).press(forDuration: Double(op.ms ?? 500) / 1000)
        case "drag":
            let from = op.from ?? [0.5, 0.5]
            let to = op.to ?? [0.5, 0.5]
            if let speed = op.velocity {
                drag(from: from, to: to, velocity: speed)
            } else {
                let frame = app.frame
                let dx = (to[0] - from[0]) * Double(frame.width)
                let dy = (to[1] - from[1]) * Double(frame.height)
                let seconds = max(Double(op.ms ?? 400) / 1000, 0.05)
                drag(from: from, to: to, velocity: (dx * dx + dy * dy).squareRoot() / seconds)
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
            app.typeText(op.text ?? "")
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
