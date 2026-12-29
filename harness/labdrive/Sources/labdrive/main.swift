import AppKit
import LabdriveCore

let usage = """
    labdrive: drives any Mac arm from scenario JSON and times its frames (harness/labdrive/AGENTS.md)

      validate <scenario.json..>
      run <scenario.json> --arm ID|arm.toml --lane agent|owner --out DIR [--control stall|ballast|input-delay] [--idle-mem MIB] [--ready-frame]
      snap <arm> --screen photos|board|reader|theme --scheme light|dark --out FILE.png
      campaign --arms all|ID,ID --lane agent|owner --campaign TAG [--rounds N]
      selftest --lane agent|owner [--no-session-check]
      session-check
      preflight [--needed]
      grants [--request]
      signposts
      a11y --arm ID|arm.toml | --app APP [--out DIR] [--campaign TAG [--lane agent|owner]]
      walk BUNDLE_ID tree|menu|click X Y [--right] [--count N]|key K..|type TEXT|drag X Y X Y|scroll X Y POINTS

    --root DIR names the checkout (default: the one around the working directory).
    Exit: 0 ok, 1 the run failed, 2 usage, 3 not run here (session, grants, a target or an app that is missing),
    4 a campaign that ran to its end and is short of cells or controls.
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

/// The verbs that drive an app, one at a time on a machine; all but the a11y and hand walks time frames or take them.
let driving: Set<String> = ["run", "snap", "campaign", "selftest", "session-check", "a11y", "walk"]
let timing: Set<String> = ["run", "snap", "campaign", "selftest"]

/// Held from the first verb that drives until the process ends.
var runLock: RunLock?

func perform(_ verb: String, _ rest: [String]) throws {
    if driving.contains(verb) {
        // The user's home, not BASALT_LAB_HOME: every tree's driver shares the one screen.
        runLock = try RunLock(file: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/basalt-lab/labdrive.lock"))
    }
    if timing.contains(verb) { try Desktop.holdRefresh() }
    switch verb {
    case "validate":
        let a = try Arguments(rest, options: [])
        guard !a.positionals.isEmpty else { throw LabError.usage("name the scenario files") }
        let scenarios = try Scenario.load(files: a.positionals.map { URL(fileURLWithPath: $0) })
        for s in scenarios { say("ok \(s.id) \(s.title): \(s.steps.count) steps\(s.kpis.isEmpty ? "" : ", times " + s.kpis.joined(separator: " "))") }
        say("\(scenarios.count) scenarios")

    case "run":
        let a = try Arguments(rest, options: ["arm", "lane", "out", "control", "idle-mem", "root"], flags: ["ready-frame"])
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
        // A hello twin plays the floor of the journey, as in a campaign.
        let request = RunRequest(scenario: arms[0].helloOf == nil ? scenario : scenario.floor, arm: arms[0], control: control, idleMiB: idle, id: "\(arms[0].id)-\(scenario.id)", readyFrame: a.has("ready-frame"))
        let result = try Runner.run(request, app: host.appURL(arms[0]), out: out, sampler: sampler)
        let file = out.appendingPathComponent(request.id + ".json")
        try writeResult(result, request: request, lane: lane, to: file)
        for r in result.readings { say("\(r.kpi) \(String(format: "%.2f", r.value ?? median(r.samples) ?? 0)) \(r.unit) (n=\(r.samples.count))") }
        if let s = result.scroll { say("frames \(s.frames), hitches \(s.hitches), stalls \(result.stalls)") }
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
        let a = try Arguments(rest, options: ["arms", "lane", "campaign", "rounds", "root", "frames"], flags: ["resume"])
        let root = try requireRoot(a["root"]), lane = try a.lane()
        let arms = try loadArms(a.required("arms"), root)
        guard !arms.isEmpty else { throw LabError.usage("no Mac arm has an arm.toml") }
        guard let rounds = Int(a["rounds"] ?? "20"), rounds > 0 else { throw LabError.usage("--rounds is a number above 0") }
        let scenarios = try Scenario.load(directory: root.appendingPathComponent("spec/scenarios"))
        let tag = try a.required("campaign")
        let sampler = Sampler(root: root), host = LiveHost(campaign: tag, lane: lane, sampler: sampler, resumable: a.has("resume"))
        try sampler.requireBuilt()
        if !host.resumable { try host.requireFresh(arms, kpis: scenarios.flatMap(\.kpis)) }
        // Before anything is written: a campaign on a blocked console would spend its tag on "not run" cells.
        try Desktop.preflight()
        // Now, not at the first run: the right to open it may not last (SignpostStream).
        _ = try SignpostStream.open()
        let snapshot = Campaign.isSnapshot(tag)
        if snapshot { say("campaign: \(tag) is a snapshot: a run with failed gates is kept and marked") }
        let report = try Campaign(arms: arms, scenarios: scenarios, lane: lane, rounds: rounds, snapshot: snapshot, host: host).execute()
        if let frames = a["frames"] { Snap.all(arms.filter { $0.helloOf == nil }, host: host, into: URL(fileURLWithPath: frames, isDirectory: true), sampler: sampler) }
        let short = report.short.map { "\n  " + $0 }.joined()
        if let why = report.stopped { throw LabError.failed("stopped after too many rejected runs in a row: \(why)\nshort:\(short)") }
        if !report.short.isEmpty { throw LabError.short("short after the extra rounds:\(short)") }

    case "selftest":
        let a = try Arguments(rest, options: ["lane", "root"], flags: ["no-session-check"])
        try Selftest.run(lane: a.lane(), root: findRoot(a["root"]), sessionCheck: !a.has("no-session-check"))

    case "session-check":
        let a = try Arguments(rest, options: ["root"])
        let root = try requireRoot(a["root"])
        try Desktop.preflight()
        let status = try Selftest.sessionCheck(root)
        guard status == 0 else { throw LabError.notRun("session") }

    case "grants":
        let a = try Arguments(rest, options: [], flags: ["request"])
        if a.has("request") { Desktop.requestGrants() }
        let missing = Desktop.missingGrants()
        say("grants: " + (missing.isEmpty ? "ok" : "missing " + missing.joined(separator: ", ")))
        if !missing.isEmpty { throw LabError.notRun("grants") }

    case "walk":
        let a = try Arguments(rest, options: ["count"], flags: ["right"])
        guard let bundleID = a.positionals.first else { throw LabError.usage("walk takes a bundle id and a step") }
        guard let count = Int(a["count"] ?? "1") else { throw LabError.usage("--count is 1 to 3") }
        try WalkRun.run(bundleID, try Walk(Array(a.positionals.dropFirst()), right: a.has("right"), count: count))

    case "signposts":
        _ = try Arguments(rest, options: [])
        _ = try SignpostStream.open()
        say("signposts: ok, the live stream delivers")

    case "preflight":
        let a = try Arguments(rest, options: [], flags: ["needed"])
        guard a.positionals.isEmpty else { throw LabError.usage("preflight takes no name") }
        guard a.has("needed") else {
            try Desktop.preflight()
            say("preflight: clear")
            break
        }
        // An Errand's check: 0 only on an observed problem, so it closes the Errand once the console is clear.
        let problem = Desktop.problem()
        say("preflight: " + (problem ?? "clear"))
        if problem == nil { exit(1) }

    case "a11y":
        let a = try Arguments(rest, options: ["arm", "app", "out", "campaign", "lane", "root"])
        let root = findRoot(a["root"]), sampler = Sampler(root: root ?? URL(fileURLWithPath: "."))
        var arm: Arm?, app: URL
        if let path = a["app"] {
            app = URL(fileURLWithPath: path).standardizedFileURL
            // A fixture places its targets in the arm file of the directory beside it.
            let file = app.deletingPathExtension().appendingPathComponent("arm.toml")
            if FileManager.default.fileExists(atPath: file.path) { arm = try loadArms(file.path, app)[0] }
        } else {
            let root = try requireRoot(a["root"])
            let found = try loadArms(a.required("arm"), root)
            guard found.count == 1 else { throw LabError.usage("--arm names one arm") }
            arm = found[0]
            app = LiveHost(campaign: "a11y", lane: .agent, sampler: sampler).appURL(found[0])
        }
        let campaign = a["campaign"]
        if campaign != nil, arm == nil || a["app"] != nil { throw LabError.usage("--campaign records an arm: use --arm") }
        let lane = a["lane"] == nil ? Lane.agent : try a.lane()
        let out = a["out"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.temporaryDirectory.appendingPathComponent("labdrive-a11y")
        let verdicts = try A11yRun.run(arm: arm, app: app, out: out)
        for v in verdicts {
            say("\(v.item) \(v.result.rawValue)")
            v.details.prefix(5).forEach { say("    \($0)") }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(verdicts).write(to: out.appendingPathComponent("a11y.json"))
        if let campaign, let arm { try sampler.record(a11y: verdicts, campaign: campaign, lane: lane, arm: arm) }
        func count(_ r: A11yResult) -> Int { verdicts.filter { $0.result == r }.count }
        say("a11y: \(count(.pass)) pass, \(count(.fail)) fail, \(count(.notApplicable)) n/a (\(out.path)/a11y.json)")

    case "help", "--help", "-h": say(usage)
    default: throw LabError.usage("unknown verb \(verb) (labdrive help)")
    }
}

disclaimSelf()
_ = Desktop.starter
let words = Array(CommandLine.arguments.dropFirst())
guard let verb = words.first else {
    say(usage)
    exit(2)
}

// The driver blocks its own thread; the main thread runs the event loop AppKit and the capture service answer on.
let application = NSApplication.shared
application.setActivationPolicy(.prohibited)
// Also holds the display on: an idle display turns off and locks the console, and then every later run of a lane is "not run".
let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical, .idleDisplaySleepDisabled], reason: "a measured run")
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
