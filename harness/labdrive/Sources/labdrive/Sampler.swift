import Foundation
import LabdriveCore

/// The external sampler (harness/sampler/AGENTS.md): gates, env.json, footprint and the results files are its job.
struct Sampler {
    let root: URL
    private let tool: URL

    init(root: URL) {
        self.root = root
        tool = ProcessInfo.processInfo.environment["LAB_SAMPLER"].map { URL(fileURLWithPath: $0) }
            ?? root.appendingPathComponent("harness/sampler/target/release/sampler")
    }

    func requireBuilt() throws {
        guard FileManager.default.isExecutableFile(atPath: tool.path) else { throw LabError.usage("the sampler is not built: make labdrive") }
    }

    /// Runs the sampler; any failure is a usage error, except a gate (exit 3), whose reason comes back.
    @discardableResult
    func call(_ arguments: [String]) throws -> String? {
        try requireBuilt()
        let r = try runTool(tool, arguments, cwd: root)
        if r.status == 0 { return nil }
        let why = r.err.trimmingCharacters(in: .whitespacesAndNewlines)
        guard r.status == 3 else { throw LabError.usage("sampler \(arguments[0]) exited \(r.status): \(why)") }
        return why.hasPrefix("sampler: ") ? String(why.dropFirst("sampler: ".count)) : why
    }

    func baseline(out: URL) throws { try call(["baseline", "--out", out.path]) }

    /// Runs until terminated; the file is flushed at every tick.
    func watch(pid: pid_t, family: Family, baseline: URL?, out: URL) throws -> Process {
        try requireBuilt()
        let p = Process()
        p.executableURL = tool
        p.arguments = ["watch", "--pid", "\(pid)", "--family", family.rawValue, "--seconds", "3600", "--out", out.path]
            + (baseline.map { ["--baseline", $0.path] } ?? [])
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        return p
    }
}

/// A campaign on this machine.
struct LiveHost: CampaignHost {
    let campaign: String
    let lane: Lane
    let sampler: Sampler
    /// `--resume`: an interrupted campaign goes on; its finished runs stay.
    var resumable = false

    private var results: URL { sampler.root.appendingPathComponent("results") }
    private var raw: URL { sampler.root.appendingPathComponent("build/measure/\(campaign)") }

    /// Beside the lane directories, so that removing results/<campaign> forgets the runs with their readings.
    private func keptFile(_ id: String) -> URL { results.appendingPathComponent("\(campaign)/resume/\(lane.rawValue)/\(id).json") }

    func kept(_ id: String) throws -> RunResult? {
        guard resumable, FileManager.default.fileExists(atPath: keptFile(id).path) else { return nil }
        // An unreadable file is an error: driving the run again would record it a second time.
        do { return try JSONDecoder().decode(RunResult.self, from: Data(contentsOf: keptFile(id))) }
        catch { throw LabError.usage("\(keptFile(id).path): \(error)") }
    }

    func keep(_ id: String, _ result: RunResult) throws {
        // only a campaign that may be taken up again: `make measure` leaves no such files in results/
        guard resumable else { return }
        try FileManager.default.createDirectory(at: keptFile(id).deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(result).write(to: keptFile(id), options: .atomic)
    }

    /// A second campaign of the same tag would mix two sessions in one cell.
    func requireFresh(_ arms: [Arm], kpis: [String]) throws {
        let dir = results.appendingPathComponent("\(campaign)/\(lane.rawValue)")
        if let file = Campaign.taken(lane: dir, arms: arms.map(\.id), kpis: kpis) {
            throw LabError.usage("\(file.path) exists: take another CAMPAIGN, leave the arm out of ARMS, or remove the lane's files")
        }
    }

    func appURL(_ arm: Arm) -> URL { URL(fileURLWithPath: arm.app, relativeTo: URL(fileURLWithPath: sampler.root.path, isDirectory: true)).absoluteURL }

    func blocker(_ arm: Arm) -> String? {
        do {
            _ = try ArmProcess.executable(of: appURL(arm))
            return nil
        } catch LabError.notRun(let why) { return why } catch { return "\(error)" }
    }

    func consoleProblem() -> String? { Desktop.problem() }

    func gateFailure(session: Bool, env: String?) throws -> String? {
        try sampler.call(["gates", "--repo", sampler.root.path] + (session ? ["--session"] : [])
            + (env.map { ["--env", envFile($0).path] } ?? []))
    }

    private func envFile(_ id: String) -> URL { results.appendingPathComponent("\(campaign)/env/\(id).json") }

    func writeEnv(id: String) throws { try sampler.call(["env", "--repo", sampler.root.path, "--out", envFile(id).path]) }

    func run(_ request: RunRequest) throws -> RunResult {
        let result = try Runner.run(request, app: appURL(request.arm), out: raw, sampler: sampler)
        try writeResult(result, request: request, lane: lane, to: raw.appendingPathComponent(request.id + ".json"))
        return result
    }

    private func cell(_ arm: String, _ env: String) -> [String] {
        ["--campaign", campaign, "--lane", lane.rawValue, "--arm", arm, "--env", env, "--results", results.path]
    }

    func record(arm: String, kpi: String, env: String, _ outcome: Outcome) throws {
        if resumable, case .run = outcome {
            let file = results.appendingPathComponent("\(campaign)/\(lane.rawValue)/\(arm)/\(kpi).jsonl")
            if FileManager.default.fileExists(atPath: file.path), try Campaign.holds(run: env, lines: String(contentsOf: file, encoding: .utf8)) { return }
        }
        var arguments = ["record"] + cell(arm, env) + ["--kpi", kpi]
        switch outcome {
        case .run(let reading, let warmup):
            let samples = String(decoding: try JSONEncoder().encode(reading.samples), as: UTF8.self)
            arguments += ["--unit", reading.unit, "--samples", samples]
            if let value = reading.value { arguments += ["--value=\(value)"] }
            if warmup { arguments.append("--warmup") }
            if let gate = reading.gateFailed { arguments.append("--gate-failed=\(gate)") }
        case .rejected(let why): arguments += ["--rejected", "--reason", why]
        case .notRun(let why): arguments += ["--status", "not run", "--reason", why]
        }
        try sampler.call(arguments)
    }

    func judge(arm: String, control: Control, env: String, expected: Double?, baseline: Double?, observed: Double) throws {
        try sampler.call(["control"] + cell(arm, env) + ["--kind", control.rawValue, "--observed=\(observed)"]
            + (expected.map { ["--expected=\($0)"] } ?? []) + (baseline.map { ["--baseline=\($0)"] } ?? []))
        log("\(env): observed \(observed), \(expected.map { "expected \($0)" } ?? "baseline \(baseline ?? 0)")")
    }

    func log(_ line: String) { say(line) }
}

private struct RunFile: Encodable {
    let id, scenario, arm: String
    let lane: Lane
    let control: Control?
    let result: RunResult
}

func writeResult(_ result: RunResult, request: RunRequest, lane: Lane, to file: URL) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    let line = RunFile(id: request.id, scenario: request.scenario.id, arm: request.arm.id, lane: lane, control: request.control, result: result)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try (encoder.encode(line) + Data("\n".utf8)).write(to: file)
}
