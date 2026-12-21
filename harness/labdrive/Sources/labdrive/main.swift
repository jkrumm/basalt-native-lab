import AppKit
import LabdriveCore

let usage = """
    labdrive: drives any Mac arm from scenario JSON and times its frames (harness/labdrive/AGENTS.md)

      validate <scenario.json..>
      run <scenario.json> --arm ID|arm.toml --lane agent|owner --out DIR [--control stall|ballast|input-delay] [--idle-mem MIB]
      snap <arm> --screen photos|board|reader|theme --scheme light|dark --out FILE.png
      campaign --arms all|ID,ID --lane agent|owner --campaign TAG [--rounds N]
      selftest --lane agent|owner [--no-session-check]
      session-check
      grants [--request]

    --root DIR names the checkout (default: the one around the working directory).
    Exit: 0 ok, 1 the run failed, 2 usage, 3 not run here (session, grants, a target or an app that is missing).
    """

func say(_ line: String) {
    print(line)
    fflush(stdout)
}

/// The checkout: --root, else the first directory upward that holds spec/scenarios.
func findRoot(_ given: String?) -> URL? {
    if let given { return URL(fileURLWithPath: given, isDirectory: true).standardizedFileURL }
    var dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    while dir.path != "/" {
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent("spec/scenarios").path) { return dir }
        dir.deleteLastPathComponent()
    }
    return nil
}

func requireRoot(_ given: String?) throws -> URL {
    guard let root = findRoot(given) else { throw LabError.usage("not in a checkout: pass --root") }
    return root
}

/// Arms by id, or one by the path of its file (the fixture's).
func loadArms(_ ids: String, _ root: URL) throws -> [Arm] {
    guard ids.hasSuffix(".toml") else { return try ArmCatalog.select(ids, from: ArmCatalog.load(root: root)) }
    do { return [try Arm(toml: String(contentsOfFile: ids, encoding: .utf8))] } catch { throw LabError.usage("\(ids): \(error)") }
}

func one(_ positionals: [String], _ what: String) throws -> String {
    guard positionals.count == 1 else { throw LabError.usage("name one \(what)") }
    return positionals[0]
}

func perform(_ verb: String, _ rest: [String]) throws {
    switch verb {
    case "validate":
        let a = try Arguments(rest, options: [])
        guard !a.positionals.isEmpty else { throw LabError.usage("name the scenario files") }
        let scenarios = try Scenario.load(files: a.positionals.map { URL(fileURLWithPath: $0) })
        for s in scenarios { say("ok \(s.id) \(s.title): \(s.steps.count) steps\(s.kpis.isEmpty ? "" : ", times " + s.kpis.joined(separator: " "))") }
        say("\(scenarios.count) scenarios")

    case "run":
        let a = try Arguments(rest, options: ["arm", "lane", "out", "control", "idle-mem", "root"])
        let root = try requireRoot(a["root"]), lane = try a.lane(), out = URL(fileURLWithPath: try a.required("out"), isDirectory: true)
        let scenario = try Scenario.load(files: [URL(fileURLWithPath: one(a.positionals, "scenario file"))])[0]
        let ids = try a.required("arm")
        let arms = try loadArms(ids, root)
        guard arms.count == 1 else { throw LabError.usage("--arm names one arm") }
        var control: Control?
        if let name = a["control"] {
            guard let known = Control(rawValue: name) else { throw LabError.usage("--control is stall, ballast or input-delay") }
            control = known
        }
        var idle: Double?
        if let text = a["idle-mem"] {
            guard let n = Double(text) else { throw LabError.usage("--idle-mem is a number of MiB") }
            idle = n
        }
        let sampler = Sampler(root: root), host = LiveHost(campaign: "run", lane: lane, sampler: sampler)
        let request = RunRequest(scenario: scenario, arm: arms[0], control: control, idleMiB: idle, id: "\(arms[0].id)-\(scenario.id)")
        let result = try Runner.run(request, app: host.appURL(arms[0]), out: out, sampler: sampler)
        let file = out.appendingPathComponent(request.id + ".json")
        try writeResult(result, request: request, lane: lane, to: file)
        for r in result.readings { say("\(r.kpi) \(String(format: "%.2f", r.value ?? median(r.samples) ?? 0)) \(r.unit) (n=\(r.samples.count))") }
        if let s = result.scroll { say("frames \(s.frames), hitches \(s.hitches)") }
        result.notes.forEach(say)
        say("ok \(scenario.id) \(arms[0].id): \(file.path)")

    case "snap":
        let a = try Arguments(rest, options: ["screen", "scheme", "out", "root"])
        let root = try requireRoot(a["root"]), sampler = Sampler(root: root)
        let arm = try loadArms(one(a.positionals, "arm"), root)[0]
        guard let screen = Screen(rawValue: try a.required("screen")) else { throw LabError.usage("--screen is photos, board, reader or theme") }
        let scheme = try a.required("scheme")
        guard ["light", "dark"].contains(scheme) else { throw LabError.usage("--scheme is light or dark") }
        let app = LiveHost(campaign: "snap", lane: .agent, sampler: sampler).appURL(arm)
        try Snap.run(arm: arm, app: app, screen: screen, scheme: scheme, out: URL(fileURLWithPath: a.required("out")), sampler: sampler)

    case "campaign":
        let a = try Arguments(rest, options: ["arms", "lane", "campaign", "rounds", "root"])
        let root = try requireRoot(a["root"]), lane = try a.lane()
        let arms = try loadArms(a.required("arms"), root)
        guard !arms.isEmpty else { throw LabError.usage("no Mac arm has an arm.toml") }
        guard let rounds = Int(a["rounds"] ?? "20"), rounds > 0 else { throw LabError.usage("--rounds is a number above 0") }
        let scenarios = try Scenario.load(directory: root.appendingPathComponent("spec/scenarios"))
        let sampler = Sampler(root: root), host = LiveHost(campaign: try a.required("campaign"), lane: lane, sampler: sampler)
        try sampler.requireBuilt()
        try host.requireFresh(arms)
        try Campaign(arms: arms, scenarios: scenarios, lane: lane, rounds: rounds, host: host).execute()

    case "selftest":
        let a = try Arguments(rest, options: ["lane", "root"], flags: ["no-session-check"])
        try Selftest.run(lane: a.lane(), root: findRoot(a["root"]), sessionCheck: !a.has("no-session-check"))

    case "session-check":
        let a = try Arguments(rest, options: ["root"])
        let status = try Selftest.sessionCheck(requireRoot(a["root"]))
        guard status == 0 else { throw LabError.notRun("session") }

    case "grants":
        let a = try Arguments(rest, options: [], flags: ["request"])
        if a.has("request") { Desktop.requestGrants() }
        let missing = Desktop.missingGrants()
        say("grants: " + (missing.isEmpty ? "ok" : "missing " + missing.joined(separator: ", ")))
        if !missing.isEmpty { throw LabError.notRun("grants") }

    case "help", "--help", "-h": say(usage)
    default: throw LabError.usage("unknown verb \(verb) (labdrive help)")
    }
}

disclaimSelf()
let words = Array(CommandLine.arguments.dropFirst())
guard let verb = words.first else {
    say(usage)
    exit(2)
}

// The driver blocks its own thread; the main thread runs the event loop AppKit and the capture service answer on.
let application = NSApplication.shared
application.setActivationPolicy(.prohibited)
let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "a measured run")
let driver = Thread {
    do {
        try perform(verb, Array(words.dropFirst()))
        exit(0)
    } catch let e as LabError {
        if case .notRun = e { say("\(e)") } else { FileHandle.standardError.write(Data("labdrive: \(e)\n".utf8)) }
        exit(e.exitCode)
    } catch {
        FileHandle.standardError.write(Data("labdrive: \(error)\n".utf8))
        exit(2)
    }
}
driver.qualityOfService = .userInteractive
driver.stackSize = 8 << 20
driver.start()
application.run()
