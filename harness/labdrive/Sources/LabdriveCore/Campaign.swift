import Foundation

public enum Lane: String, Codable, Sendable { case agent, owner }

/// The positive controls, as `--lab-control` and `sampler control --kind` name them.
public enum Control: String, Codable, Sendable { case stall, ballast, inputDelay = "input-delay" }

/// One KPI of one run.
public struct Reading: Codable, Equatable, Sendable {
    public let kpi: String
    public let unit: String
    public let samples: [Double]
    /// Set when the run's value is not the sampler's rule over the samples.
    public let value: Double?
    /// The gates the run failed and was kept in spite of: a snapshot's only.
    public var gateFailed: String?

    public init(kpi: String, unit: String, samples: [Double], value: Double? = nil) {
        self.kpi = kpi
        self.unit = unit
        self.samples = samples
        self.value = value
    }
}

/// What a run that went through brought back.
public struct RunResult: Codable, Equatable, Sendable {
    public var readings: [Reading] = []
    public var scroll: ScrollStats?
    /// `lab.stall` signposts of the arm inside the scroll window: the stalls the stall control forced.
    public var stalls = 0
    /// Footprint at the end of the last settle, MiB.
    public var footprintMiB: Double?
    /// Window size in points; every arm opens at 1280 x 800 (spec/arm-toml.md).
    public var window: [Double] = []
    public var notes: [String] = []

    public init() {}
}

public struct RunRequest: Equatable, Sendable {
    public let scenario: Scenario
    public let arm: Arm
    public let control: Control?
    /// This round's idle-mem, which mem-retained subtracts.
    public let idleMiB: Double?
    /// Names the run's files and its env.json.
    public let id: String
    /// The scheme of a rating frame (`Snap`): its snap is the display over the backdrop. Nil for a scenario, whose snap keeps the window alone.
    public let frame: String?
    /// Keep the frame that showed `lab.ready` as `<id>-ready.png` (`run --ready-frame`). Writing it delays what follows.
    public let readyFrame: Bool

    public init(scenario: Scenario, arm: Arm, control: Control? = nil, idleMiB: Double? = nil, id: String, frame: String? = nil, readyFrame: Bool = false) {
        self.scenario = scenario
        self.arm = arm
        self.control = control
        self.idleMiB = idleMiB
        self.id = id
        self.frame = frame
        self.readyFrame = readyFrame
    }
}

/// How a line reaches results/<campaign>/<lane>/<arm>/<kpi>.jsonl (`sampler record`).
public enum Outcome: Equatable, Sendable {
    case run(Reading, warmup: Bool)
    case rejected(String)
    case notRun(String)
}

/// Everything a campaign asks of the machine: the app and the test adapter implement it.
public protocol CampaignHost {
    /// Why this arm cannot run at all (not built), or nil.
    func blocker(_ arm: Arm) -> String?
    /// Why the console cannot show a window now (locked, a grant missing), or nil.
    func consoleProblem() -> String?
    /// Why the run gates fail, or nil. `session` adds the session check, about two minutes. `env` is the run's env file, which
    /// gets the gate's baseline load; nil when no run is behind the check.
    func gateFailure(session: Bool, env: String?) throws -> String?
    func writeEnv(id: String) throws
    func run(_ request: RunRequest) throws -> RunResult
    func record(arm: String, kpi: String, env: String, _ outcome: Outcome) throws
    /// Whether a later start may take this campaign up again.
    var resumable: Bool { get }
    /// What an earlier start of this campaign kept of the run, or nil: such a run is not driven or recorded again.
    func kept(_ id: String) throws -> RunResult?
    /// The run is through and its readings are recorded.
    func keep(_ id: String, _ result: RunResult) throws
    func judge(arm: String, control: Control, env: String, expected: Double?, baseline: Double?, observed: Double) throws
    func log(_ line: String)
}

/// What a campaign did and did not get.
public struct CampaignReport: Equatable, Sendable {
    public var readings = 0
    public var rejected = 0
    /// The cells and controls still missing after the extra rounds, and the arms that could not run.
    public var short: [String] = []
    /// Why the lane stopped early: the gate or failure of the last of too many rejected runs in a row.
    public var stopped: String?
}

/// Round 1 of every arm, then round 2 (PROTOCOL.md section 3).
public struct Campaign {
    /// Rounds after the last one that play what is short.
    static let extraRounds = 2
    /// Rejected runs in a row that stop a lane: the host or the arm is stuck, and a quiet window is costly.
    static let rejectLimit = 10

    public let arms: [Arm]
    public let scenarios: [Scenario]
    public let lane: Lane
    public let rounds: Int
    /// A tag that is not campaign-<n>: a failed gate is recorded on the run and does not reject it.
    public let snapshot: Bool
    private let host: any CampaignHost

    public static func isSnapshot(_ tag: String) -> Bool { tag.range(of: #"^campaign-[0-9]+\z"#, options: .regularExpression) == nil }

    /// The first results file a lane of these arms would add to. Other KPIs of the arm (the cost steps') are not the lane's.
    public static func taken(lane dir: URL, arms: [String], kpis: [String]) -> URL? {
        let names = (kpis + ["controls"]).flatMap { ["\($0).jsonl", "\($0).jsonl.gz"] }
        return arms.lazy.flatMap { arm in names.map { dir.appendingPathComponent("\(arm)/\($0)") } }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Whether a results file already holds this run's value: a run cut off between two readings is driven again and must
    /// not add the first one twice. A rejected line or a mark is no value.
    public static func holds(run env: String, lines: String) throws -> Bool {
        try lines.split(separator: "\n").contains { line in
            let l = try JSONDecoder().decode(Line.self, from: Data(line.utf8))
            return l.env == env && l.rejected != true && l.status == nil
        }
    }

    private struct Line: Decodable {
        let env: String
        let rejected: Bool?
        let status: String?
    }

    /// Scenarios that time nothing are journeys: `labdrive run` drives them, a campaign does not.
    public init(arms: [Arm], scenarios: [Scenario], lane: Lane, rounds: Int, snapshot: Bool = false, host: any CampaignHost) {
        self.snapshot = snapshot
        self.arms = arms
        self.scenarios = scenarios.filter { !$0.kpis.isEmpty }
        self.lane = lane
        self.rounds = rounds
        self.host = host
    }

    private struct Cell: Hashable { let arm, kpi: String }

    private struct Ledger {
        var accepted: [Cell: Int] = [:]
        var reasons: [Cell: String] = [:]
        var judged: [String: Set<Control>] = [:]
        var readings = 0
        var rejected = 0
        /// Rejected runs in a row, per `row`.
        var inARow: [String: Int] = [:]
        /// Arms a resumable lane has cut out of this pass, and how many it plays.
        var stuck: Set<String> = []
        var playing = 0
    }

    /// The session check, made before the first run that needs it. Green holds for the series, red for its round.
    private struct SessionGate {
        var verdict: String?? = nil

        /// A green verdict holds; a red one is often passing host load and is looked at again each round.
        mutating func newRound() {
            if case .some(.some) = verdict { verdict = nil }
        }
    }

    private struct Stop: Error { let why: String }

    private typealias Plan = [(arm: Arm, ready: [Scenario])]

    private func wanted(_ arm: Arm) -> [Scenario] {
        arm.helloOf == nil ? scenarios : scenarios.map(\.floor).filter { !$0.kpis.isEmpty }
    }

    @discardableResult
    public func execute() throws -> CampaignReport {
        var ledger = Ledger()
        var report = CampaignReport()
        let markEnv = "\(lane.rawValue)-campaign"
        try host.writeEnv(id: markEnv)
        var plan: Plan = []
        for arm in arms {
            let blocker = arm.problem ?? host.blocker(arm)
            var ready: [Scenario] = []
            for s in wanted(arm) {
                let missing = arm.missingTargets(for: s)
                let why = blocker ?? (missing.isEmpty ? nil : "arm.toml places no target \(missing.joined(separator: ", "))")
                if why == nil { ready.append(s) }
                for kpi in s.kpis { ledger.reasons[Cell(arm: arm.id, kpi: kpi)] = why }
            }
            if let blocker {
                host.log("\(arm.id): not run (\(blocker))")
                report.short.append("\(arm.id): not run (\(blocker))")
            }
            plan.append((arm, ready))
        }

        ledger.playing = plan.filter { !$0.ready.isEmpty }.count
        do {
            try play(plan, &ledger)
        } catch let stop as Stop {
            report.stopped = stop.why
        }

        // A cell with no accepted run is "not run" with its reason, never a number (docs/spikes/session.md). A stopped lane
        // that will be taken up again writes no mark: the mark would outlast the runs that fill the cell later.
        for arm in arms where report.stopped == nil || !host.resumable {
            for kpi in wanted(arm).flatMap(\.kpis) {
                let cell = Cell(arm: arm.id, kpi: kpi)
                guard ledger.accepted[cell] == nil else { continue }
                try host.record(arm: arm.id, kpi: kpi, env: markEnv, .notRun(ledger.reasons[cell] ?? report.stopped ?? "only dropped warm-up runs"))
            }
        }
        for (arm, ready) in plan {
            for s in ready {
                let needed = needed(s)
                for kpi in s.kpis {
                    let have = ledger.accepted[Cell(arm: arm.id, kpi: kpi)] ?? 0
                    if have < needed { report.short.append("\(arm.id) \(kpi): \(have) of \(needed) runs") }
                }
            }
            for control in unjudged(arm, ready, ledger) { report.short.append("\(arm.id): control \(control.rawValue) not judged") }
        }
        report.readings = ledger.readings
        report.rejected = ledger.rejected
        host.log("campaign: \(ledger.readings) readings recorded, \(ledger.rejected) runs rejected")
        return report
    }

    /// The accepted runs a cell of this scenario needs: the protocol's repeats, or fewer rounds, without the warm-ups.
    private func needed(_ s: Scenario) -> Int { max(0, min(rounds, s.repeats) - s.warmup) }

    private func shortfall(_ arm: Arm, _ s: Scenario, _ ledger: Ledger) -> Int {
        max(0, needed(s) - (s.kpis.map { ledger.accepted[Cell(arm: arm.id, kpi: $0)] ?? 0 }.min() ?? 0))
    }

    private func play(_ plan: Plan, _ ledger: inout Ledger) throws {
        // As few checks as possible: each one is an Instruments recording that costs the host several GB.
        var session = SessionGate()
        for round in 1...max(1, min(rounds, scenarios.map(\.repeats).max() ?? 1)) {
            session.newRound()
            for (arm, ready) in plan where !ready.isEmpty {
                var idle: Double?
                for s in ready where round <= s.repeats {
                    if ledger.stuck.contains(arm.id) { break }
                    let id = "\(lane.rawValue)-\(arm.id)-\(s.id)-r\(String(format: "%02d", round))"
                    try measure(arm, s, id: id, warmup: round <= s.warmup, idle: &idle, ledger: &ledger, session: &session)
                }
                if round == 1 { try controls(arm, ready, ledger: &ledger, session: &session) }
            }
        }

        for extra in 1...Self.extraRounds {
            let missing = plan.map { arm, ready in ready.map { shortfall(arm, $0, ledger) } }
            let most = missing.flatMap { $0 }.max() ?? 0
            guard most > 0 || plan.contains(where: { !unjudged($0.arm, $0.ready, ledger).isEmpty }) else { return }
            host.log("extra round \(extra) of \(Self.extraRounds): playing what is short")
            session.newRound()
            for id in ledger.stuck { ledger.inARow[id] = 0 }
            ledger.stuck = []
            // Still one run of every arm at a time, as in a round.
            for turn in 0..<most {
                for ((arm, ready), short) in zip(plan, missing) {
                    var play = zip(ready, short).filter { $0.1 > turn }.map(\.0)
                    // mem-retained subtracts an idle-mem of the same pass.
                    if play.contains(where: { $0.kpis.contains("mem-retained") }), !play.contains(where: { $0.kpis.contains("idle-mem") }),
                       let base = ready.first(where: { $0.kpis.contains("idle-mem") }) {
                        play.insert(base, at: 0)
                    }
                    var idle: Double?
                    for s in play {
                        if ledger.stuck.contains(arm.id) { break }
                        let id = "\(lane.rawValue)-\(arm.id)-\(s.id)-x\(extra)-\(String(format: "%02d", turn + 1))"
                        try measure(arm, s, id: id, warmup: false, idle: &idle, ledger: &ledger, session: &session)
                    }
                }
            }
            for (arm, ready) in plan where !unjudged(arm, ready, ledger).isEmpty {
                try controls(arm, ready, ledger: &ledger, session: &session)
            }
        }
    }

    private func measure(_ arm: Arm, _ s: Scenario, id: String, warmup: Bool, idle: inout Double?, ledger: inout Ledger, session: inout SessionGate) throws {
        func accept(_ reading: Reading) {
            if !warmup { ledger.accepted[Cell(arm: arm.id, kpi: reading.kpi), default: 0] += 1 }
            if reading.kpi == "idle-mem" { idle = reading.samples.first }
        }
        if let r = try host.kept(id) {
            r.readings.forEach(accept)
            ledger.inARow[row(arm)] = 0
            return
        }
        let result: Result<RunResult, LabError>
        if s.kpis.contains("mem-retained"), idle == nil {
            try host.writeEnv(id: id)
            result = .failure(.notRun("no idle-mem reading in this round to subtract"))
        } else {
            result = try attempt(RunRequest(scenario: s, arm: arm, idleMiB: idle, id: id), ledger: &ledger, session: &session)
        }
        switch result {
        case .success(let r):
            for reading in r.readings {
                try host.record(arm: arm.id, kpi: reading.kpi, env: id, .run(reading, warmup: warmup))
                accept(reading)
                ledger.readings += 1
            }
            try host.keep(id, r)
        case .failure(let why):
            ledger.rejected += 1
            for kpi in s.kpis {
                try host.record(arm: arm.id, kpi: kpi, env: id, .rejected(why.reason))
                ledger.reasons[Cell(arm: arm.id, kpi: kpi)] = why.reason
            }
            try stopIfStuck(arm, &ledger, why)
        }
    }

    /// What rejected runs in a row are counted over: the lane, or in a resumable one each arm, so that the arms playing
    /// between a dead arm's runs do not hide it.
    private func row(_ arm: Arm) -> String { host.resumable ? arm.id : "" }

    /// Too many rejected runs in a row stop a watched lane: a quiet window is costly. A resumable lane runs unattended, so it
    /// cuts out the arm that lost them, until the next extra round, and stops only when no arm is left.
    private func stopIfStuck(_ arm: Arm, _ ledger: inout Ledger, _ why: LabError) throws {
        let lost = ledger.inARow[row(arm), default: 0]
        guard lost >= Self.rejectLimit else { return }
        if host.resumable {
            ledger.stuck.insert(arm.id)
            if ledger.stuck.count < ledger.playing {
                host.log("\(arm.id): cut out after \(lost) rejected runs in a row: \(why.reason)")
                return
            }
        }
        throw Stop(why: why.reason)
    }

    /// One run behind its gates, tried twice. A usage error is the harness's own and ends the campaign. A run that was
    /// tried and lost counts towards the rejected runs in a row; a red session check tries nothing and does not.
    private func attempt(_ request: RunRequest, ledger: inout Ledger, session: inout SessionGate) throws -> Result<RunResult, LabError> {
        var why = LabError.notRun("never tried")
        try host.writeEnv(id: request.id)
        for turn in 1...2 {
            var failed: [String] = []
            var blocked = host.consoleProblem().map { "session: \($0)" }
            if blocked == nil, lane == .agent, request.scenario.needsSession, let red = try sessionVerdict(&session) {
                guard snapshot else { return .failure(.notRun(red)) }
                failed.append(red)
            }
            if blocked == nil, let red = try host.gateFailure(session: false, env: request.id) {
                if snapshot { failed.append(red) } else { blocked = red }
            }
            if let blocked {
                why = .notRun(blocked)
            } else {
                do {
                    var result = try host.run(request)
                    if !failed.isEmpty {
                        for i in result.readings.indices { result.readings[i].gateFailed = failed.joined(separator: "; ") }
                        host.log("\(request.id): kept with failed gates (snapshot): \(failed.joined(separator: "; "))")
                    }
                    host.log("\(request.id): ok" + result.readings.map { " \($0.kpi)=\(Self.short($0))" }.joined())
                    ledger.inARow[row(request.arm)] = 0
                    return .success(result)
                } catch let e as LabError {
                    if case .usage = e { throw e }
                    why = e
                }
            }
            host.log("\(request.id): try \(turn) of 2: \(why)")
        }
        ledger.inARow[row(request.arm), default: 0] += 1
        return .failure(why)
    }

    private func sessionVerdict(_ session: inout SessionGate) throws -> String? {
        if let known = session.verdict { return known }
        var red = try host.gateFailure(session: true, env: nil)
        if red != nil { red = try host.gateFailure(session: true, env: nil) }
        session.verdict = .some(red)
        if let red { host.log("session gate: \(red)") }
        return red
    }

    /// The controls this arm's scenarios call for that have no verdict yet.
    private func unjudged(_ arm: Arm, _ ready: [Scenario], _ ledger: Ledger) -> [Control] {
        let kpis = Set(ready.flatMap(\.kpis))
        var wanted: [Control] = []
        if kpis.contains("scroll-p95") { wanted.append(.stall) }
        if !kpis.isDisjoint(with: ["idle-mem", "mem-10k", "mem-retained"]) { wanted.append(.ballast) }
        if kpis.contains("key-to-screen") { wanted.append(.inputDelay) }
        return wanted.filter { ledger.judged[arm.id]?.contains($0) != true }
    }

    /// The positive controls of an arm that have no verdict. One that cannot run stays unrecorded: the sampler reads its
    /// KPIs as pending.
    private func controls(_ arm: Arm, _ ready: [Scenario], ledger: inout Ledger, session: inout SessionGate) throws {
        let due = unjudged(arm, ready, ledger)
        func run(_ s: Scenario, _ control: Control?, _ name: String) throws -> (RunResult, String)? {
            let id = "\(lane.rawValue)-\(arm.id)-control-\(name)"
            if let r = try host.kept(id) { return (r, id) }
            if ledger.stuck.contains(arm.id) { return nil }
            switch try attempt(RunRequest(scenario: s, arm: arm, control: control, idleMiB: nil, id: id), ledger: &ledger, session: &session) {
            case .success(let r):
                try host.keep(id, r)
                return (r, id)
            case .failure(let why):
                host.log("\(id): not judged")
                try stopIfStuck(arm, &ledger, why)
                return nil
            }
        }
        func judge(_ control: Control, env: String, expected: Double?, baseline: Double?, observed: Double) throws {
            try host.judge(arm: arm.id, control: control, env: env, expected: expected, baseline: baseline, observed: observed)
            ledger.judged[arm.id, default: []].insert(control)
        }

        if due.contains(.stall), let s = ready.first(where: { $0.kpis.contains("scroll-p95") }), let (r, env) = try run(s, .stall, "stall"), let scroll = r.scroll {
            // The arm says what it forced: the capture misses frames, so its own count cannot say (spec/arm-toml.md).
            if r.stalls > 0 {
                try judge(.stall, env: env, expected: Double(r.stalls), baseline: nil, observed: Double(scroll.hitches))
            } else {
                host.log("\(env): not judged, the arm posted no lab.stall")
            }
        }
        if due.contains(.ballast), let base = try run(.footprint, nil, "ballast-base")?.0.footprintMiB,
           let (r, env) = try run(.footprint, .ballast, "ballast"), let loaded = r.footprintMiB {
            try judge(.ballast, env: env, expected: nil, baseline: base, observed: loaded)
        }
        if due.contains(.inputDelay), let s = ready.first(where: { $0.kpis.contains("key-to-screen") }),
           let base = try run(s, nil, "input-delay-base").flatMap({ Self.keyToScreen($0.0) }),
           let (r, env) = try run(s, .inputDelay, "input-delay"), let delayed = Self.keyToScreen(r) {
            try judge(.inputDelay, env: env, expected: nil, baseline: base, observed: delayed)
        }
    }

    private static func keyToScreen(_ r: RunResult) -> Double? {
        r.readings.first(where: { $0.kpi == "key-to-screen" }).flatMap { median($0.samples) }
    }

    private static func short(_ r: Reading) -> String { String(format: "%.1f%@", r.value ?? median(r.samples) ?? 0, r.unit) }
}
