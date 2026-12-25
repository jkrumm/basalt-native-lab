import Foundation
import Testing
@testable import LabdriveCore

private final class FakeHost: CampaignHost {
    var ran: [String] = []
    var records: [(arm: String, kpi: String, env: String, outcome: Outcome)] = []
    var verdicts: [(arm: String, control: Control, expected: Double?, baseline: Double?, observed: Double)] = []
    var requests: [RunRequest] = []
    var sessionChecks = 0
    var envs: Set<String> = []

    var blocked: Set<String> = []
    var console: String?
    var gate: (Int) -> String? = { _ in nil }
    var session: String?
    var failing: (RunRequest) -> LabError? = { _ in nil }
    var stalls = 37
    var scroll = ScrollStats(intervals: [8], frames: 2280, hitches: 38, hitchRatio: 1)
    private var gates = 0

    func blocker(_ arm: Arm) -> String? { blocked.contains(arm.id) ? "\(arm.id).app is not built" : nil }
    func consoleProblem() -> String? { console }
    var gatedEnvs: [String] = []
    func gateFailure(session wanted: Bool, env: String?) throws -> String? {
        if wanted { sessionChecks += 1; return session }
        #expect(env.map(envs.contains) == true)   // every run's gate writes into that run's env file
        if let env { gatedEnvs.append(env) }
        gates += 1
        return gate(gates)
    }
    func writeEnv(id: String) throws { envs.insert(id) }
    func run(_ q: RunRequest) throws -> RunResult {
        if let e = failing(q) { throw e }
        ran.append(q.id)
        requests.append(q)
        var r = RunResult()
        let slow = q.control == .inputDelay ? 50.0 : 0
        r.readings = q.scenario.kpis.map { Reading(kpi: $0, unit: "u", samples: [$0 == "idle-mem" ? 123 : 20 + slow]) }
        if q.scenario.kpis.contains("scroll-p95") { (r.scroll, r.stalls) = (scroll, stalls) }
        r.footprintMiB = q.control == .ballast ? 301 : 100
        return r
    }
    var resumable = false
    var keptRuns: [String: RunResult] = [:]
    func kept(_ id: String) throws -> RunResult? { keptRuns[id] }
    func keep(_ id: String, _ result: RunResult) throws { keptRuns[id] = result }
    func record(arm: String, kpi: String, env: String, _ outcome: Outcome) throws {
        #expect(envs.contains(env))   // the sampler refuses a line whose env is not there
        records.append((arm, kpi, env, outcome))
    }
    func judge(arm: String, control: Control, env: String, expected: Double?, baseline: Double?, observed: Double) throws {
        #expect(envs.contains(env))
        verdicts.append((arm, control, expected, baseline, observed))
    }
    func log(_ line: String) {}

    func outcomes(_ arm: String, _ kpi: String) -> [Outcome] { records.filter { $0.arm == arm && $0.kpi == kpi }.map(\.outcome) }
}

private func arm(_ id: String, without missing: Set<String> = [], family: String = "family = \"single\"\n") throws -> Arm {
    let targets = TargetName.all.subtracting(missing).map { "\"\($0)\" = [0.5, 0.5]" }.joined(separator: "\n")
    return try Arm(toml: family + "id = \"\(id)\"\nplatform = \"macos\"\nbundle_id = \"b\"\napp_path = \"p\"\n[targets]\n\(targets)")
}

@Suite struct CampaignTests {
    private let scenarios: [Scenario]
    private let host = FakeHost()

    init() throws { scenarios = try Scenario.load(directory: repoRoot.appendingPathComponent("spec/scenarios")) }

    @discardableResult
    private func run(_ arms: [Arm], lane: Lane = .agent, rounds: Int, snapshot: Bool = false) throws -> CampaignReport {
        try Campaign(arms: arms, scenarios: scenarios, lane: lane, rounds: rounds, snapshot: snapshot, host: host).execute()
    }

    @Test func aSecondStartKeepsFinishedRunsAndDrivesTheRest() throws {
        host.failing = { $0.id.hasSuffix("r02") && $0.arm.id == "b" ? .usage("interrupted") : nil }
        #expect(throws: LabError.usage("interrupted")) { try run([arm("a"), arm("b")], rounds: 2) }
        let (first, records) = (Set(host.ran), host.records.count)
        host.ran = []
        host.failing = { _ in nil }
        try run([arm("a"), arm("b")], rounds: 2)
        #expect(!host.ran.isEmpty && Set(host.ran).isDisjoint(with: first))
        #expect(host.ran.allSatisfy { $0.contains("-b-") && $0.hasSuffix("r02") })
        #expect(host.records.dropFirst(records).allSatisfy { if case .run = $0.outcome { $0.arm == "b" } else { true } })
        #expect(host.outcomes("b", "mem-retained").count == 2)
    }

    @Test func aResumeAfterAnExtraRoundPlaysAndCountsNoRunTwice() throws {
        host.failing = { $0.id.hasSuffix("s02-r03") ? .failed("no lab.ready") : nil }
        let first = try Campaign(arms: [arm("a")], scenarios: scenarios, lane: .owner, rounds: 3, host: host).execute()
        #expect(host.ran.contains { $0.hasSuffix("s02-x1-01") } && first.short.isEmpty)
        let records = host.records.count
        host.ran = []
        let second = try Campaign(arms: [arm("a")], scenarios: scenarios, lane: .owner, rounds: 3, host: host).execute()
        #expect(host.ran.isEmpty && second.short.isEmpty)   // the extra run is kept and fills the cell
        #expect(!host.records.dropFirst(records).contains { if case .run = $0.outcome { true } else { false } })
    }

    @Test func aReadingThatIsAlreadyInTheResultsIsKnown() throws {
        let lines = """
        {"env":"r01","value":1}
        {"env":"r02","rejected":true,"reason":"gate load"}
        {"env":"r03","status":"not run","reason":"locked"}

        """
        #expect(try Campaign.holds(run: "r01", lines: lines))
        for env in ["r02", "r03", "r04"] { #expect(try !Campaign.holds(run: env, lines: lines)) }
        #expect(throws: (any Error).self) { try Campaign.holds(run: "r01", lines: "{") }
    }

    @Test func aStoppedLaneThatIsTakenUpAgainWritesNoNotRunMark() throws {
        host.resumable = true
        host.failing = { _ in .failed("no lab.ready") }
        let report = try Campaign(arms: [arm("a")], scenarios: scenarios, lane: .owner, rounds: 3, host: host).execute()
        #expect(report.stopped == "no lab.ready")
        #expect(!host.records.contains { if case .notRun = $0.outcome { true } else { false } })
    }

    @Test func aResumableLaneCutsADeadArmAndPlaysTheOthers() throws {
        host.resumable = true
        var lost: Set<String> = []
        host.failing = { q in
            guard q.arm.id == "a" else { return nil }
            lost.insert(q.id)
            return .failed("no lab.ready")
        }
        let report = try Campaign(arms: [arm("a"), arm("b")], scenarios: scenarios, lane: .owner, rounds: 3, host: host).execute()
        #expect(report.stopped == nil && !report.short.isEmpty && report.short.allSatisfy { $0.hasPrefix("a") })
        #expect(host.ran.contains { $0.hasSuffix("r03") && $0.contains("-b-") })
        #expect(lost.count == (1 + Campaign.extraRounds) * Campaign.rejectLimit, "\(lost.count)")   // cut out, not tried for every run
    }

    @Test func roundOneOfEveryArmThenRoundTwo() throws {
        try run([arm("a"), arm("b")], rounds: 2)
        let measured = host.ran.filter { !$0.contains("control") }
        let blocks = measured.map { String($0.split(separator: "-")[1]) + $0.suffix(3) }
        var order: [String] = []
        for b in blocks where order.last != b { order.append(b) }
        #expect(order == ["ar01", "br01", "ar02", "br02"])
        #expect(measured.prefix(7).map { $0.split(separator: "-")[2] } == ["s01", "s02", "s03", "s04", "s05", "s07", "s09"])   // no journey without a KPI
    }

    @Test func aFullCampaignMeetsTheRepeatsOfTheProtocol() throws {
        try run([arm("a")], rounds: 20)
        func runs(_ kpi: String) -> [Bool] { host.outcomes("a", kpi).compactMap { if case .run(_, let warmup) = $0 { warmup } else { nil } } }
        #expect(runs("cold-start").count == 20 && runs("cold-start").prefix(3) == [true, true, false])
        #expect(runs("scroll-p95").count == 10 && runs("key-to-screen").count == 10)
        #expect(runs("idle-mem").count == 5 && runs("mem-10k").count == 5 && runs("mem-retained").count == 5)
    }

    @Test func aHelloTwinIsPlayedUpToItsFirstNamedTarget() throws {
        let hello = try Arm(toml: "family = \"single\"\nid = \"a-hello\"\nhello_of = \"a\"\nplatform = \"macos\"\nbundle_id = \"b\"\napp_path = \"p\"\n")
        try run([hello], rounds: 3)
        let kpis = Set(host.records.map(\.kpi))
        #expect(kpis == ["cold-start", "warm-start", "idle-cpu", "idle-mem"])
        #expect(host.records.allSatisfy { if case .run = $0.outcome { true } else { false } })
    }

    @Test func eachArmsControlsAreJudgedOnce() throws {
        try run([arm("a"), arm("b")], rounds: 3)
        #expect(host.verdicts.map(\.arm) == ["a", "a", "a", "b", "b", "b"])
        #expect(host.verdicts.prefix(3).map(\.control) == [.stall, .ballast, .inputDelay])
        #expect(host.verdicts[0].expected == 37 && host.verdicts[0].observed == 38)   // the arm's stalls, the capture's hitches
        #expect(host.verdicts[1].baseline == 100 && host.verdicts[1].observed == 301)
        #expect(host.verdicts[2].baseline == 20 && host.verdicts[2].observed == 70)
        #expect(!host.records.contains { $0.env.contains("control") })   // a control run is no reading
    }

    @Test func missedCapturesDoNotLowerTheExpectedStalls() throws {
        // 1922 changed frames of about 2243 drawn: frames / 60 would have expected 32
        host.scroll = ScrollStats(intervals: [8], frames: 1922, hitches: 37, hitchRatio: 197)
        try run([arm("a")], rounds: 1)
        #expect(host.verdicts[0].control == .stall && host.verdicts[0].expected == 37 && host.verdicts[0].observed == 37)
    }

    @Test func anArmThatPostsNoStallIsNotJudged() throws {
        host.stalls = 0
        try run([arm("a")], rounds: 1)
        #expect(!host.verdicts.contains { $0.control == .stall })
    }

    @Test func retainedMemorySubtractsThisRoundsIdle() throws {
        try run([arm("a")], rounds: 1)
        #expect(host.requests.first { $0.scenario.id == "s07" }?.idleMiB == 123)
    }

    @Test func aGateIsRetriedOnceThenTheRunIsRejected() throws {
        host.gate = { $0 == 1 ? "gate load" : nil }
        try run([arm("a")], rounds: 1)
        #expect(!host.records.contains { if case .rejected = $0.outcome { true } else { false } })

        let second = FakeHost()
        second.gate = { $0 <= 2 ? "gate load" : nil }
        try Campaign(arms: [arm("a")], scenarios: scenarios, lane: .agent, rounds: 3, host: second).execute()
        #expect(second.outcomes("a", "cold-start").first == .rejected("gate load"))
        #expect(second.outcomes("a", "cold-start").count == 3)   // rounds 2 and 3 ran: no mark
    }

    @Test func aRedSessionCheckLeavesScrollAndKeysNotRun() throws {
        host.session = "gate session"
        let report = try run([arm("a"), arm("b")], rounds: 2)
        #expect(host.sessionChecks == 8)   // a red verdict: once a round, extra ones too, and its retry, not once a run
        #expect(report.stopped == nil)   // a red session check tries no run
        #expect(report.short.contains("a key-to-screen: 0 of 2 runs"))
        for kpi in ["scroll-p95", "hitch-ratio", "key-to-screen"] {
            #expect(host.outcomes("b", kpi).last == .notRun("gate session"))
            #expect(!host.outcomes("b", kpi).contains { if case .run = $0 { true } else { false } })
        }
        #expect(host.outcomes("a", "warm-start").count == 3)   // two dropped warm-ups and the mark that says so
        #expect(host.outcomes("a", "mem-10k").count == 2)
        #expect(host.verdicts.map(\.control) == [.ballast, .ballast])
    }

    @Test func aGreenSessionCheckHoldsForTheSeries() throws {
        try run([arm("a"), arm("b")], rounds: 3)
        #expect(host.sessionChecks == 1)
    }

    @Test func theOwnerLaneHasNoSessionCheck() throws {
        host.session = "gate session"
        try run([arm("a")], lane: .owner, rounds: 1)
        #expect(host.sessionChecks == 0 && host.verdicts.count == 3)
    }

    @Test func aLockedConsoleGivesNoNumber() throws {
        host.console = "the console is locked"
        try run([arm("a")], rounds: 2)
        #expect(host.ran.isEmpty && host.verdicts.isEmpty)
        for kpi in scenarios.flatMap(\.kpis) {
            guard case .notRun(let why)? = host.outcomes("a", kpi).last else { Issue.record("\(kpi) has no mark"); continue }
            #expect(why.contains("locked") || kpi == "mem-retained")
        }
    }

    @Test func anArmThatIsNotBuiltAndATargetThatIsMissing() throws {
        host.blocked = ["a"]
        try run([arm("a"), arm("b", without: ["board.card"])], rounds: 1)
        #expect(!host.ran.contains { $0.contains("-a-") })
        #expect(host.outcomes("a", "idle-cpu") == [.notRun("a.app is not built")])
        #expect(host.outcomes("b", "key-to-screen") == [.notRun("arm.toml places no target board.card")])
        #expect(host.outcomes("b", "idle-cpu").count == 1)
    }

    @Test func anArmWithoutAFamilyGivesNoMemoryFigure() throws {
        try run([arm("a", family: "")], rounds: 1)
        #expect(host.ran.isEmpty)
        #expect(host.outcomes("a", "idle-mem") == [.notRun("arm.toml of a names no family (spec/arm-toml.md)")])
    }

    @Test func aShortCellIsPlayedAgainAfterTheLastRound() throws {
        host.failing = { q in ["r01", "r02", "r03"].contains(where: { q.id == "agent-b-s04-\($0)" }) ? .failed("no lab.ready") : nil }
        let report = try run([arm("a"), arm("b")], rounds: 20)
        #expect(report.short.isEmpty && report.stopped == nil)
        #expect(host.ran.filter { $0.contains("-x1-") } == ["agent-b-s04-x1-01", "agent-b-s04-x1-02", "agent-b-s04-x1-03"])
        #expect(!host.ran.contains { $0.contains("-x2-") })
    }

    @Test func aCellStillShortAfterTwoExtraRoundsIsNamed() throws {
        host.failing = { q in q.scenario.id == "s02" && q.arm.id == "a" ? .failed("no lab.ready") : nil }
        let report = try run([arm("a")], rounds: 3)
        #expect(report.short == ["a warm-start: 0 of 1 runs"])
        #expect(host.outcomes("a", "warm-start").filter { $0 == .rejected("no lab.ready") }.count == 5)   // 3 rounds, 2 extra
    }

    @Test func retainedMemoryIsPlayedAgainWithAnIdleOfItsPass() throws {
        var tries = 0
        host.failing = { q in
            guard q.id == "agent-a-s07-r01" else { return nil }
            tries += 1
            return .failed("no lab.ready")
        }
        let report = try run([arm("a")], rounds: 1)
        #expect(tries == 2 && report.short.isEmpty)
        #expect(host.ran.suffix(2) == ["agent-a-s03-x1-01", "agent-a-s07-x1-01"])
        #expect(host.requests.last?.idleMiB == 123)
    }

    @Test func aControlThatCouldNotRunIsPlayedAgain() throws {
        var tries = 0
        host.failing = { q in
            guard q.id == "agent-a-control-ballast" else { return nil }
            tries += 1
            return tries <= 2 ? .failed("no lab.ready") : nil
        }
        let report = try run([arm("a")], rounds: 1)
        #expect(report.short.isEmpty)
        #expect(host.verdicts.map(\.control) == [.stall, .inputDelay, .ballast])
    }

    @Test func tenRejectedRunsInARowStopTheLaneAndNameTheGate() throws {
        host.gate = { _ in "load: some process at 40 %" }
        let report = try run([arm("a"), arm("b")], rounds: 20)
        #expect(report.stopped == "load: some process at 40 %")
        // Six tries of a, its three controls, then b's first run: ten lost in a row (a's mem-retained tried nothing).
        #expect(report.rejected == 8 && host.ran.isEmpty)
        #expect(!report.short.isEmpty)
        #expect(host.outcomes("b", "idle-cpu") == [.notRun("load: some process at 40 %")])   // every cell still has its line
    }

    @Test func aSnapshotKeepsARunWithAFailedGateAndSaysSo() throws {
        host.gate = { _ in "load" }
        host.session = "session"
        let report = try run([arm("a")], rounds: 3, snapshot: true)
        #expect(report.rejected == 0 && report.short.isEmpty && report.stopped == nil)
        func gates(_ kpi: String) -> Set<String?> { Set(host.outcomes("a", kpi).compactMap { if case .run(let r, _) = $0 { r.gateFailed } else { nil } }) }
        #expect(gates("warm-start") == ["load"])
        #expect(gates("scroll-p95") == ["session; load"])
    }

    @Test func onlyACampaignNumberIsOfficial() {
        #expect(!Campaign.isSnapshot("campaign-1") && !Campaign.isSnapshot("campaign-12"))
        for tag in ["rehearsal", "campaign-", "campaign-1b", "campaign-1\n", "x-campaign-1"] { #expect(Campaign.isSnapshot(tag)) }
    }

    @Test func theCostStepsFilesDoNotTakeALane() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lane-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("a"), withIntermediateDirectories: true)
        let kpis = scenarios.flatMap(\.kpis)
        func put(_ name: String) throws { try Data().write(to: dir.appendingPathComponent("a/\(name)")) }
        try put("bundle-size.jsonl")
        try put("loc.jsonl.gz")
        #expect(Campaign.taken(lane: dir, arms: ["a"], kpis: kpis) == nil)
        try put("controls.jsonl.gz")
        #expect(Campaign.taken(lane: dir, arms: ["a"], kpis: kpis)?.lastPathComponent == "controls.jsonl.gz")
        #expect(Campaign.taken(lane: dir, arms: ["b"], kpis: kpis) == nil)
    }

    @Test func aFailedRunIsTriedAgainAndAHarnessErrorEndsIt() throws {
        var tries = 0
        host.failing = { q in
            guard q.scenario.id == "s02" else { return nil }
            tries += 1
            return .failed("no lab.ready")
        }
        try run([arm("a")], rounds: 1)
        #expect(tries == 2 && host.outcomes("a", "warm-start").first == .rejected("no lab.ready"))
        host.failing = { _ in .usage("sampler record exited 2") }
        #expect(throws: LabError.usage("sampler record exited 2")) { try run([arm("a")], rounds: 1) }
    }
}
