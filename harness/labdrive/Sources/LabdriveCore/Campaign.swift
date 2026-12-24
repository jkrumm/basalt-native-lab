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

    public init(scenario: Scenario, arm: Arm, control: Control? = nil, idleMiB: Double? = nil, id: String) {
        self.scenario = scenario
        self.arm = arm
        self.control = control
        self.idleMiB = idleMiB
        self.id = id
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
    func judge(arm: String, control: Control, env: String, expected: Double?, baseline: Double?, observed: Double) throws
    func log(_ line: String)
}

/// Round 1 of every arm, then round 2 (PROTOCOL.md section 3).
public struct Campaign {
    public let arms: [Arm]
    public let scenarios: [Scenario]
    public let lane: Lane
    public let rounds: Int
    private let host: any CampaignHost

    /// Scenarios that time nothing are journeys: `labdrive run` drives them, a campaign does not.
    public init(arms: [Arm], scenarios: [Scenario], lane: Lane, rounds: Int, host: any CampaignHost) {
        self.arms = arms
        self.scenarios = scenarios.filter { !$0.kpis.isEmpty }
        self.lane = lane
        self.rounds = rounds
        self.host = host
    }

    private struct Cell: Hashable { let arm, kpi: String }

    private struct Ledger {
        var accepted: Set<Cell> = []
        var reasons: [Cell: String] = [:]
        var rejected = 0
    }

    /// The session check, made before the first run that needs it. Green holds for the series, red for its round.
    private struct SessionGate { var verdict: String?? = nil }

    /// Returns the number of accepted readings.
    @discardableResult
    public func execute() throws -> Int {
        var ledger = Ledger()
        var total = 0
        let markEnv = "\(lane.rawValue)-campaign"
        try host.writeEnv(id: markEnv)
        var plan: [(arm: Arm, scenarios: [Scenario])] = []
        func wanted(_ arm: Arm) -> [Scenario] {
            arm.helloOf == nil ? scenarios : scenarios.map(\.floor).filter { !$0.kpis.isEmpty }
        }
        for arm in arms {
            let blocker = arm.problem ?? host.blocker(arm)
            var ready: [Scenario] = []
            for s in wanted(arm) {
                let missing = arm.missingTargets(for: s)
                let why = blocker ?? (missing.isEmpty ? nil : "arm.toml places no target \(missing.joined(separator: ", "))")
                if why == nil { ready.append(s) }
                for kpi in s.kpis { ledger.reasons[Cell(arm: arm.id, kpi: kpi)] = why }
            }
            if let blocker { host.log("\(arm.id): not run (\(blocker))") }
            plan.append((arm, ready))
        }

        // As few checks as possible: each one is an Instruments recording that costs the host several GB.
        var session = SessionGate()
        for round in 1...max(1, min(rounds, scenarios.map(\.repeats).max() ?? 1)) {
            // A green verdict holds; a red one is often passing host load and is looked at again each round.
            if case .some(.some) = session.verdict { session.verdict = nil }
            for (arm, ready) in plan where !ready.isEmpty {
                var idle: Double?
                for s in ready where round <= s.repeats {
                    let id = "\(lane.rawValue)-\(arm.id)-\(s.id)-r\(String(format: "%02d", round))"
                    let result: Result<RunResult, LabError>
                    if s.kpis.contains("mem-retained"), idle == nil {
                        try host.writeEnv(id: id)
                        result = .failure(.notRun("no idle-mem reading in this round to subtract"))
                    } else {
                        result = try attempt(RunRequest(scenario: s, arm: arm, idleMiB: idle, id: id), session: &session)
                    }
                    switch result {
                    case .success(let r):
                        for reading in r.readings {
                            try host.record(arm: arm.id, kpi: reading.kpi, env: id, .run(reading, warmup: round <= s.warmup))
                            if round > s.warmup { ledger.accepted.insert(Cell(arm: arm.id, kpi: reading.kpi)) }
                            total += 1
                            if reading.kpi == "idle-mem" { idle = reading.samples.first }
                        }
                    case .failure(let why):
                        ledger.rejected += 1
                        for kpi in s.kpis {
                            try host.record(arm: arm.id, kpi: kpi, env: id, .rejected(why.reason))
                            ledger.reasons[Cell(arm: arm.id, kpi: kpi)] = why.reason
                        }
                    }
                }
                if round == 1 { try controls(arm, ready, session: &session) }
            }
        }

        // A cell with no accepted run is "not run" with its reason, never a number (docs/spikes/session.md).
        for arm in arms {
            for kpi in wanted(arm).flatMap(\.kpis) {
                let cell = Cell(arm: arm.id, kpi: kpi)
                guard !ledger.accepted.contains(cell) else { continue }
                try host.record(arm: arm.id, kpi: kpi, env: markEnv, .notRun(ledger.reasons[cell] ?? "only dropped warm-up runs"))
            }
        }
        host.log("campaign: \(total) readings recorded, \(ledger.rejected) runs rejected")
        return total
    }

    /// One run behind its gates, tried twice. A usage error is the harness's own and ends the campaign.
    private func attempt(_ request: RunRequest, session: inout SessionGate) throws -> Result<RunResult, LabError> {
        var why = LabError.notRun("never tried")
        try host.writeEnv(id: request.id)
        for turn in 1...2 {
            if let problem = host.consoleProblem() {
                why = .notRun("session: \(problem)")
            } else if lane == .agent, request.scenario.needsSession, let red = try sessionVerdict(&session) {
                return .failure(.notRun(red))
            } else if let red = try host.gateFailure(session: false, env: request.id) {
                why = .notRun(red)
            } else {
                do {
                    let result = try host.run(request)
                    host.log("\(request.id): ok" + result.readings.map { " \($0.kpi)=\(Self.short($0))" }.joined())
                    return .success(result)
                } catch let e as LabError {
                    if case .usage = e { throw e }
                    why = e
                }
            }
            host.log("\(request.id): try \(turn) of 2: \(why)")
        }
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

    /// The three positive controls of an arm. One that cannot run stays unrecorded: the sampler reads its KPIs as pending.
    private func controls(_ arm: Arm, _ ready: [Scenario], session: inout SessionGate) throws {
        func run(_ s: Scenario, _ control: Control?, _ name: String) throws -> (RunResult, String)? {
            let id = "\(lane.rawValue)-\(arm.id)-control-\(name)"
            guard case .success(let r) = try attempt(RunRequest(scenario: s, arm: arm, control: control, idleMiB: nil, id: id), session: &session) else {
                host.log("\(id): not judged")
                return nil
            }
            return (r, id)
        }

        if let s = ready.first(where: { $0.kpis.contains("scroll-p95") }), let (r, env) = try run(s, .stall, "stall"), let scroll = r.scroll {
            // The arm says what it forced: the capture misses frames, so its own count cannot say (spec/arm-toml.md).
            if r.stalls > 0 {
                try host.judge(arm: arm.id, control: .stall, env: env, expected: Double(r.stalls), baseline: nil, observed: Double(scroll.hitches))
            } else {
                host.log("\(env): not judged, the arm posted no lab.stall")
            }
        }
        if ready.contains(where: { !Set($0.kpis).isDisjoint(with: ["idle-mem", "mem-10k", "mem-retained"]) }),
           let base = try run(.footprint, nil, "ballast-base")?.0.footprintMiB, let (r, env) = try run(.footprint, .ballast, "ballast"), let loaded = r.footprintMiB {
            try host.judge(arm: arm.id, control: .ballast, env: env, expected: nil, baseline: base, observed: loaded)
        }
        if let s = ready.first(where: { $0.kpis.contains("key-to-screen") }), let base = try run(s, nil, "input-delay-base").flatMap({ Self.keyToScreen($0.0) }),
           let (r, env) = try run(s, .inputDelay, "input-delay"), let delayed = Self.keyToScreen(r) {
            try host.judge(arm: arm.id, control: .inputDelay, env: env, expected: nil, baseline: base, observed: delayed)
        }
    }

    private static func keyToScreen(_ r: RunResult) -> Double? {
        r.readings.first(where: { $0.kpi == "key-to-screen" }).flatMap { median($0.samples) }
    }

    private static func short(_ r: Reading) -> String { String(format: "%.1f%@", r.value ?? median(r.samples) ?? 0, r.unit) }
}
