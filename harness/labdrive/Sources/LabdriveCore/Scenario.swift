import Foundation

public enum Screen: String, Sendable, CaseIterable { case photos, board, reader, theme }

/// What an input op waits for: a change inside `watch` after the event was posted.
public struct Reaction: Equatable, Sendable {
    public let watch: Location
    public let timeoutMs: Double
    /// False: the op does not look at the screen.
    public let expected: Bool
    /// `expect: "dismiss"`: what covers the window leaves it, so `Frames.dismissShare` of the watched pixels differ; a
    /// blinking caret or a moved highlight is no answer. A key only.
    public var dismisses = false
}

public struct Wheel: Equatable, Sendable {
    public let target: Location
    /// Length of the motion; with `untilEnd` the longest it may take.
    public let seconds: Double
    public let untilEnd: Bool
    /// Points a second at the peak and the trough of each pulse; the floor keeps every frame of a fluid arm different.
    public let velocity: Double
    public let floor: Double
    public let pulseSeconds: Double

    /// Speed at a time into the motion: a cosine between velocity and floor, at the peak at 0.
    public func speed(at seconds: Double) -> Double {
        let mid = (velocity + floor) / 2, swing = (velocity - floor) / 2
        return mid + swing * cos(2 * .pi * seconds / pulseSeconds)
    }
}

public enum Op: Equatable, Sendable {
    case launch(Screen)
    case reset
    case goto(Screen)
    case waitReady(timeoutS: Double)
    case settle(seconds: Double)
    case wheel(Wheel)
    case key(KeyCombo, count: Int, Reaction)
    case click([Location], clicks: Int, count: Int, Reaction)
    case drag(from: Location, to: Location, count: Int, Reaction)
    case type(String, intervalMs: Double, Reaction)
    case snap(String)

    public var name: String {
        switch self {
        case .launch: "launch"
        case .reset: "reset"
        case .goto: "goto"
        case .waitReady: "wait_ready"
        case .settle: "settle"
        case .wheel: "wheel"
        case .key: "key"
        case .click: "click"
        case .drag: "drag"
        case .type: "type"
        case .snap: "snap"
        }
    }

    /// The KPIs this op can time.
    var kpis: Set<String> {
        switch self {
        case .waitReady: ["cold-start", "warm-start"]
        case .settle: ["idle-cpu", "idle-mem", "mem-10k", "mem-retained"]
        case .wheel: ["scroll-p95", "hitch-ratio"]
        case .key, .click: ["tti"]
        case .type: ["key-to-screen"]
        default: []
        }
    }

    var locations: [Location] {
        switch self {
        case .goto(let screen): [.named("nav." + screen.rawValue)]
        case .wheel(let w): [w.target]
        case .key(_, _, let r): r.expected ? [r.watch] : []
        case .click(let at, _, _, let r): at + (r.expected ? [r.watch] : [])
        case .drag(let from, let to, _, let r): [from, to] + (r.expected ? [r.watch] : [])
        case .type(_, _, let r): [r.watch]
        default: []
        }
    }
}

public struct Step: Equatable, Sendable {
    public let op: Op
    public let kpis: [String]
}

/// One spec/scenarios/sNN-*.json: a journey of ops, the same file for every arm.
public struct Scenario: Equatable, Sendable {
    public let id: String
    public let title: String
    /// Runs in a full campaign (PROTOCOL.md section 3); the first `warmup` of them are dropped.
    public let repeats: Int
    public let warmup: Int
    public private(set) var steps: [Step]

    /// What a hello twin plays: it places no target and shows nothing to act on, so the steps before the first that needs
    /// a named place.
    public var floor: Scenario {
        var floor = self
        floor.steps = Array(steps.prefix { step in !step.op.locations.contains { if case .named = $0 { true } else { false } } })
        return floor
    }

    public var kpis: [String] { steps.flatMap(\.kpis) }

    public var targetNames: Set<String> {
        Set(steps.flatMap(\.op.locations).compactMap { if case .named(let n) = $0 { n } else { nil } })
    }

    /// KPIs the agent lane reports only while the session check passes (PROTOCOL.md section 1, harness/sampler/AGENTS.md).
    public var needsSession: Bool { !Set(kpis).isDisjoint(with: ["scroll-p95", "hitch-ratio", "key-to-screen"]) }

    public init(json: Data) throws {
        let object: Any
        do { object = try JSONSerialization.jsonObject(with: json) } catch { throw LabError.usage("not JSON: \(error.localizedDescription)") }
        let f = try Fields(object, "scenario")
        id = try f.string("id")
        title = try f.string("title")
        repeats = try f.int("repeats", 1...100, default: 1)
        warmup = try f.int("warmup", 0...99, default: 0)
        guard let list = f.take("steps") as? [Any], !list.isEmpty else { throw LabError.usage("steps is missing or empty") }
        steps = try list.enumerated().map { i, raw in
            do { return try Self.step(raw) } catch { throw LabError.usage("step \(i + 1): \(error)") }
        }
        try f.finish()
        try check()
    }

    private func check() throws {
        guard id.wholeMatch(of: /s[0-9]{2}/) != nil else { throw LabError.usage("id \(id) is not sNN") }
        guard warmup < repeats else { throw LabError.usage("warmup \(warmup) leaves no run of \(repeats)") }
        let ops = steps.map(\.op.name)
        guard ops.filter({ $0 == "launch" }).count == 1, let launch = ops.firstIndex(of: "launch") else { throw LabError.usage("a scenario has exactly one launch") }
        guard ops[..<launch].allSatisfy({ $0 == "reset" }), !ops[(launch + 1)...].contains("reset") else {
            throw LabError.usage("only reset may come before launch, and only there")
        }
        guard launch + 1 < ops.count, ops[launch + 1] == "wait_ready" else { throw LabError.usage("wait_ready follows launch") }
        for (i, op) in ops.enumerated() where op == "goto" {
            guard i + 1 < ops.count, ops[i + 1] == "wait_ready" else { throw LabError.usage("wait_ready follows goto") }
        }
        guard Set(kpis).count == kpis.count else { throw LabError.usage("a KPI is timed twice") }
        if let start = kpis.first(where: { $0 == "cold-start" || $0 == "warm-start" }) {
            guard steps[launch + 1].kpis.contains(start) else { throw LabError.usage("\(start) belongs to the wait_ready after launch") }
            guard (start == "cold-start") == (launch > 0) else { throw LabError.usage("cold-start needs a reset, warm-start none") }
        }
        if kpis.contains("tti"), !kpis.contains(where: { $0.hasSuffix("-start") }) { throw LabError.usage("tti needs a timed start") }
    }

    private static func step(_ raw: Any) throws -> Step {
        let f = try Fields(raw, "step")
        let op: Op
        switch try f.string("op") {
        case "launch": op = .launch(try f.screen("screen"))
        case "reset": op = .reset
        case "goto": op = .goto(try f.screen("screen"))
        case "wait_ready": op = .waitReady(timeoutS: try f.number("timeout_s", 0.1...300, default: 30))
        case "settle": op = .settle(seconds: try f.number("seconds", 0.05...600))
        case "wheel": op = .wheel(try wheel(f))
        case "key": op = .key(try KeyCombo(f.string("key")), count: try f.int("count", 1...1000, default: 1), try f.reaction(required: false))
        case "click":
            op = .click(try f.targets(), clicks: try f.int("clicks", 1...3, default: 1), count: try f.int("count", 1...1000, default: 1), try f.reaction(required: false))
        case "drag":
            op = .drag(from: try f.location("from"), to: try f.location("to"), count: try f.int("count", 1...1000, default: 1), try f.reaction(required: false))
        case "type":
            let text = try f.string("text")
            op = .type(text, intervalMs: try f.number("interval_ms", 20...5000, default: 150), try f.reaction(required: true))
        case "snap": op = .snap(try f.string("name"))
        case let other: throw LabError.usage("unknown op \(other)")
        }
        switch op {
        case .click(_, _, _, let r), .drag(_, _, _, let r), .type(_, _, let r):
            guard !r.dismisses else { throw LabError.usage("only a key expects \"dismiss\"") }
        default: break
        }
        let kpis = try f.strings("kpi")
        if let wrong = kpis.first(where: { !op.kpis.contains($0) }) { throw LabError.usage("\(op.name) does not time \(wrong)") }
        if kpis.contains("tti") {
            switch op {
            case .key(_, 1, let r) where r.expected: break
            case .click(let at, _, 1, let r) where r.expected && at.count == 1: break
            default: throw LabError.usage("tti is one key or click that expects a change")
            }
        }
        try f.finish()
        return Step(op: op, kpis: kpis)
    }

    private static func wheel(_ f: Fields) throws -> Wheel {
        let until = try f.optionalString("until")
        guard until == nil || until == "end" else { throw LabError.usage("until is \"end\"") }
        let velocity = try f.number("velocity", 100...50_000)
        return Wheel(
            target: try f.location("target"), seconds: try f.number("seconds", 1...600), untilEnd: until == "end",
            velocity: velocity, floor: try f.number("floor", 100...velocity, default: velocity),
            pulseSeconds: try f.number("pulse_s", 0.2...60, default: 2))
    }

    /// Reads and checks a set of files: the name starts with the id, and no id comes twice.
    public static func load(files: [URL]) throws -> [Scenario] {
        var seen: Set<String> = []
        return try files.map { file in
            let name = file.lastPathComponent
            do {
                let s = try Scenario(json: Data(contentsOf: file))
                guard name.hasPrefix(s.id + "-") || name == s.id + ".json" else { throw LabError.usage("the file name does not start with the id \(s.id)") }
                guard seen.insert(s.id).inserted else { throw LabError.usage("the id \(s.id) appears twice") }
                return s
            } catch { throw LabError.usage("\(name): \(error)") }
        }
    }

    public static func load(directory: URL) throws -> [Scenario] {
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try load(files: files)
    }

    /// The journey of the ballast control: footprint 10 s after Photos is ready. No scenario file, no KPI.
    public static let footprint = try! Scenario(json: Data(#"""
        {"id": "s00", "title": "footprint of the ballast control", "steps": [
          {"op": "launch", "screen": "photos"}, {"op": "wait_ready"}, {"op": "settle", "seconds": 10}]}
        """#.utf8))   // a constant, parsed by the tests
}

/// Typed access to a JSON object that refuses a key nobody read.
private final class Fields {
    private var left: [String: Any]

    init(_ raw: Any, _ what: String) throws {
        guard let object = raw as? [String: Any] else { throw LabError.usage("a \(what) is an object") }
        left = object
    }

    func take(_ key: String) -> Any? { left.removeValue(forKey: key) }

    func finish() throws {
        guard left.isEmpty else { throw LabError.usage("unknown key \(left.keys.sorted().joined(separator: ", "))") }
    }

    func string(_ key: String) throws -> String {
        guard let v = take(key) as? String, !v.isEmpty else { throw LabError.usage("\(key) is missing or not a string") }
        return v
    }

    func optionalString(_ key: String) throws -> String? { left[key] == nil ? nil : try string(key) }

    /// A string or an array of strings; absent is empty.
    func strings(_ key: String) throws -> [String] {
        guard let v = take(key) else { return [] }
        if let one = v as? String { return [one] }
        guard let many = v as? [String] else { throw LabError.usage("\(key) is a string or an array of strings") }
        return many
    }

    func number(_ key: String, _ range: ClosedRange<Double>, default fallback: Double? = nil) throws -> Double {
        guard let raw = take(key) else {
            guard let fallback else { throw LabError.usage("\(key) is missing") }
            return fallback
        }
        guard let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), range.contains(n.doubleValue) else {
            throw LabError.usage("\(key) is a number from \(range.lowerBound) to \(range.upperBound)")
        }
        return n.doubleValue
    }

    func int(_ key: String, _ range: ClosedRange<Int>, default fallback: Int) throws -> Int {
        let n = try number(key, Double(range.lowerBound)...Double(range.upperBound), default: Double(fallback))
        guard n == n.rounded() else { throw LabError.usage("\(key) is a whole number") }
        return Int(n)
    }

    func screen(_ key: String) throws -> Screen {
        let name = try string(key)
        guard let screen = Screen(rawValue: name) else { throw LabError.usage("unknown screen \(name)") }
        return screen
    }

    func location(_ key: String) throws -> Location {
        guard let raw = take(key) else { throw LabError.usage("\(key) is missing") }
        return try Self.location(raw)
    }

    /// `target` or, for a click that goes round several, `targets`.
    func targets() throws -> [Location] {
        guard let many = take("targets") else { return [try location("target")] }
        guard left["target"] == nil else { throw LabError.usage("target or targets, not both") }
        guard let list = many as? [Any], !list.isEmpty else { throw LabError.usage("targets is an array of targets") }
        return try list.map(Self.location)
    }

    /// `expect: "change"` with `watch` and `timeout_ms`.
    func reaction(required: Bool) throws -> Reaction {
        let expect = try optionalString("expect")
        guard expect == nil || expect == "change" || expect == "dismiss" else { throw LabError.usage("expect is \"change\" or \"dismiss\"") }
        let expected = required || expect != nil
        if !expected, left["watch"] != nil || left["timeout_ms"] != nil { throw LabError.usage("watch and timeout_ms need expect") }
        let watch = left["watch"] == nil ? Location.fixed(.window) : try location("watch")
        return Reaction(
            watch: watch, timeoutMs: try number("timeout_ms", 50...60_000, default: 2000), expected: expected,
            dismisses: expect == "dismiss")
    }

    private static func location(_ raw: Any) throws -> Location {
        if let name = raw as? String {
            guard TargetName.all.contains(name) else { throw LabError.usage("\(name) is no target of spec/arm-toml.md") }
            return .named(name)
        }
        guard let v = raw as? [Double] else { throw LabError.usage("a target is a name, [x, y] or [x, y, w, h]") }
        return .fixed(try Region(v))
    }
}
