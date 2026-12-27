import Foundation
import Testing
@testable import LabdriveCore

@Suite struct ScenarioTests {
    static func parse(_ steps: String, extra: String = "") throws -> Scenario {
        try Scenario(json: Data(#"{"id": "s99", "title": "t"\#(extra), "steps": [\#(steps)]}"#.utf8))
    }
    static let start = #"{"op": "launch", "screen": "photos"}, {"op": "wait_ready"}"#

    @Test func theTwelveOfTheSpec() throws {
        let all = try Scenario.load(directory: repoRoot.appendingPathComponent("spec/scenarios"))
        #expect(all.map(\.id) == (1...12).map { String(format: "s%02d", $0) })
        #expect(all.flatMap(\.kpis).sorted() == [
            "cold-start", "hitch-ratio", "idle-cpu", "idle-mem", "key-to-screen", "mem-10k", "mem-retained", "scroll-p95", "tti", "warm-start",
        ])
        // PROTOCOL.md section 3, Repeats
        let repeats = Dictionary(uniqueKeysWithValues: all.map { ($0.id, [$0.repeats, $0.warmup]) })
        #expect(repeats["s01"] == [20, 2] && repeats["s02"] == [20, 2] && repeats["s04"] == [10, 0] && repeats["s09"] == [10, 0])
        #expect(repeats["s03"] == [5, 0] && repeats["s05"] == [5, 0] && repeats["s07"] == [5, 0])
        // SPEC.md gives each scenario its title
        let spec = try String(contentsOf: repoRoot.appendingPathComponent("docs/SPEC.md"), encoding: .utf8)
        for s in all { #expect(spec.contains("| \(s.id) | \(s.title) |")) }
    }

    @Test func fiftyKeysAndTwentyCards() throws {
        let all = try Scenario.load(directory: repoRoot.appendingPathComponent("spec/scenarios"))
        let typed = all[8].steps.compactMap { if case .type(let text, _, _) = $0.op { text } else { nil } }
        #expect(typed.map(\.count) == [50])
        let drags = all[7].steps.compactMap { if case .drag(_, _, let n, _) = $0.op { n } else { nil } }
        #expect(drags == [20])
    }

    @Test(arguments: [
        #"{"op": "launch", "screen": "photos"}"#,                                    // nobody waits
        #"\#(start), {"op": "jump"}"#,
        #"\#(start), {"op": "settle"}"#,
        #"\#(start), {"op": "settle", "seconds": true}"#,
        #"\#(start), {"op": "settle", "seconds": 1, "second": 2}"#,                  // a typo
        #"\#(start), {"op": "settle", "seconds": 1, "kpi": "scroll-p95"}"#,          // the wrong op
        #"\#(start), {"op": "goto", "screen": "board"}"#,
        #"\#(start), {"op": "goto", "screen": "home"}, {"op": "wait_ready"}"#,
        #"\#(start), {"op": "click", "target": "photos.gird"}"#,
        #"\#(start), {"op": "click", "target": [0.5, 1.5]}"#,
        #"\#(start), {"op": "click", "target": "photos.cell", "watch": "photos.grid"}"#,
        #"\#(start), {"op": "click", "target": "photos.cell", "kpi": "tti"}"#,
        #"\#(start), {"op": "key", "key": "hyper+k"}"#,
        #"\#(start), {"op": "wheel", "target": "photos.grid", "seconds": 1, "velocity": 200, "floor": 300}"#,
        #"\#(start), {"op": "reset"}"#,
        #"\#(start), \#(start)"#,
        #"{"op": "launch", "screen": "photos"}, {"op": "wait_ready", "kpi": "cold-start"}"#,   // cold without a reset
        #"{"op": "reset"}, {"op": "launch", "screen": "photos"}, {"op": "wait_ready", "kpi": "warm-start"}"#,
    ])
    func refuses(_ steps: String) { #expect(throws: LabError.self) { try Self.parse(steps) } }

    @Test func onlyAKeyExpectsADismissal() throws {
        let s = try Self.parse(Self.start + #", {"op": "key", "key": "return", "expect": "dismiss"}"#)
        guard case .key(_, _, let r) = s.steps.last?.op else { Issue.record("no key step"); return }
        #expect(r.expected && r.dismisses)
        refuses(Self.start + #", {"op": "click", "target": "photos.cell", "expect": "dismiss"}"#)
    }

    @Test func theWarmupLeavesRuns() {
        #expect(throws: LabError.self) { try Self.parse(Self.start, extra: #", "repeats": 2, "warmup": 2"#) }
    }

    @Test func theFileNameCarriesTheIdOnce() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let json = #"{"id": "s99", "title": "t", "steps": [\#(Self.start)]}"#
        func file(_ name: String) throws -> URL {
            let url = dir.appendingPathComponent(name)
            try json.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
        #expect(try Scenario.load(files: [file("s99-a.json")]).count == 1)
        #expect(throws: LabError.self) { try Scenario.load(files: [file("s98-a.json")]) }
        #expect(throws: LabError.self) { try Scenario.load(files: [file("s99-a.json"), file("s99-b.json")]) }
    }

    @Test func theWheelNeverStandsStill() {
        let w = Wheel(target: .fixed(.window), seconds: 20, untilEnd: false, velocity: 6000, floor: 1200, pulseSeconds: 2)
        let speeds = stride(from: 0.0, to: 20, by: 0.01).map(w.speed)
        #expect(speeds.min()! >= 1199.9 && speeds.max()! <= 6000.1 && w.speed(at: 1) < 1201)
        #expect(1200.0 / 240 >= 1)   // at least a point per event at the floor
    }

    @Test func theBallastJourneyParses() { #expect(Scenario.footprint.steps.count == 3) }
}

@Suite struct KeyTests {
    @Test func combos() throws {
        #expect(try KeyCombo("cmd+shift+k").modifiers == [.cmd, .shift])
        #expect(try KeyCombo("return").character == nil)
        #expect(KeyCombo(typing: "T").modifiers == [.shift] && KeyCombo(typing: " ").code == 49)
        #expect(throws: LabError.self) { try KeyCombo("cmd+") }
    }
}

@Suite struct ArgumentTests {
    @Test func splits() throws {
        let a = try Arguments(["s.json", "--lane", "owner", "--quick"], options: ["lane"], flags: ["quick"])
        #expect(a.positionals == ["s.json"] && a.has("quick"))
        #expect(try a.lane() == .owner)
        #expect(throws: LabError.self) { try Arguments(["--lane"], options: ["lane"]) }
        #expect(throws: LabError.self) { try Arguments(["--x", "1"], options: ["lane"]) }
        #expect(throws: LabError.self) { try Arguments(["--lane", "phone"], options: ["lane"]).lane() }
    }
}
