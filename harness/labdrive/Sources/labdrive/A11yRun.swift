import AppKit
import LabdriveCore

/// `labdrive a11y`: walks an arm's screens (or one app's window) and judges the automatic items of spec/a11y.md.
enum A11yRun {
    static func run(arm: Arm?, app: URL, out: URL) throws -> [A11yVerdict] {
        if let problem = Desktop.problem(capture: false) { throw LabError.notRun("session: \(problem)") }
        _ = try ArmProcess.executable(of: app)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let targets = arm?.targets ?? [:]
        // An arm that places no screen targets is walked as it opens.
        let screens: [A11yScreen] = arm?.family == nil ? [.app] : [.photos, .viewer, .board, .reader, .theme]
        var captures: [A11yCapture] = []
        for screen in screens {
            if screen == .viewer, targets["photos.cell"] == nil { continue }
            let seen = try capture(screen, arm: arm, app: app, log: out.appendingPathComponent("\(screen.rawValue).arm.log"))
            // The tree as judged, for reading a verdict.
            try JSONEncoder().encode(seen.root).write(to: out.appendingPathComponent("\(screen.rawValue).tree.json"))
            captures.append(seen)
        }
        return A11y.judge(captures, .mac)
    }

    private static func capture(_ screen: A11yScreen, arm: Arm?, app: URL, log: URL) throws -> A11yCapture {
        if let id = arm?.bundleID { try ArmProcess.quitRunning(bundleID: id) }
        let goto = screen == .app ? [] : ["--lab-goto", screen == .viewer ? "photos" : screen.rawValue]
        let process = try ArmProcess(app: app, arguments: goto, log: log)
        defer { process.quit() }
        var (window, root) = try settled(process)
        var targets: [String: CGRect] = [:]
        for (name, r) in arm?.targets ?? [:] {
            targets[name] = CGRect(x: window.minX + window.width * r.x, y: window.minY + window.height * r.y,
                                   width: window.width * r.w, height: window.height * r.h)
        }
        if screen == .viewer, let cell = targets["photos.cell"] {
            // Events go nowhere else (AGENTS.md): another window over the arm would take the click.
            if !Desktop.isFront(process.pid) {
                Desktop.bringToFront(process.pid)
                Clock.sleep(ms: 300)
            }
            guard Desktop.isFront(process.pid) else { throw LabError.failed("the arm's window is not frontmost") }
            _ = try Input.click(CGPoint(x: cell.midX, y: cell.midY), clicks: 2)
            (window, root) = try settled(process)
        }
        return A11yCapture(screen: screen, root: root, targets: targets)
    }

    /// The window's tree once two reads half a second apart agree on its size.
    private static func settled(_ process: ArmProcess) throws -> (CGRect, A11yNode) {
        let deadline = Clock.now() + 30_000
        var last = 0
        Clock.sleep(ms: 1500)
        while Clock.now() < deadline {
            guard process.isRunning else { throw LabError.failed("the app exited") }
            if let window = Desktop.mainWindow(of: process.pid) {
                if !Desktop.isFront(process.pid) { Desktop.bringToFront(process.pid) }
                if let root = AXTree.window(of: process.pid) {
                    let count = size(root)
                    if count > 1, count == last { return (window.bounds, root) }
                    last = count
                }
            }
            Clock.sleep(ms: 500)
        }
        throw LabError.failed("the app showed no steady window in 30 s")
    }

    private static func size(_ node: A11yNode) -> Int { node.children.reduce(1) { $0 + size($1) } }
}

extension Sampler {
    /// The voiceover run of one arm: the value is the number of items that pass; samples are 1 pass, 0 fail, -1 n/a, A1 first.
    /// An arm that cannot be walked in full is "not run": a one-screen count would read like a full walk's.
    func record(a11y verdicts: [A11yVerdict], campaign: String, lane: Lane, arm: Arm) throws {
        let env = "\(lane.rawValue)-\(arm.id)-a11y"
        try call(["env", "--repo", root.path, "--out", root.appendingPathComponent("results/\(campaign)/env/\(env).json").path])
        let cell = ["record", "--campaign", campaign, "--lane", lane.rawValue, "--arm", arm.id, "--kpi", "voiceover", "--env", env]
        if let why = arm.walkProblem {
            try call(cell + ["--status", "not run", "--reason", why])
            return
        }
        let samples = verdicts.map { $0.result == .pass ? "1" : $0.result == .fail ? "0" : "-1" }.joined(separator: ",")
        try call(cell + ["--unit", "items", "--samples", "[\(samples)]", "--value", "\(verdicts.filter { $0.result == .pass }.count)"])
    }
}
