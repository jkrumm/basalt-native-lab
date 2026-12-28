import Foundation
import LabdriveCore

/// One screen in one scheme as a PNG. The port has no scheme argument, so the Theme screen sets it, as a person would.
enum Snap {
    /// The rating frames of each arm that `dir/<arm>/<screen>-<scheme>.png` still misses, in the campaign's own process and
    /// so over its signpost stream. A frame that fails is said and left to a later `snap`.
    static func all(_ arms: [Arm], host: LiveHost, into dir: URL, sampler: Sampler) {
        for arm in arms {
            for screen in Screen.allCases {
                for scheme in ["light", "dark"] {
                    let out = dir.appendingPathComponent("\(arm.id)/\(screen.rawValue)-\(scheme).png")
                    if FileManager.default.fileExists(atPath: out.path) { continue }
                    do { try run(arm: arm, app: host.appURL(arm), screen: screen, scheme: scheme, out: out, sampler: sampler) }
                    catch { say("snap: \(arm.id) \(screen.rawValue) \(scheme) failed: \(error)") }
                }
            }
        }
    }

    static func run(arm: Arm, app: URL, screen: Screen, scheme: String, out: URL, sampler: Sampler) throws {
        let name = out.deletingPathExtension().lastPathComponent
        let back = screen == .theme ? "" : #"{"op": "goto", "screen": "\#(screen.rawValue)"}, {"op": "wait_ready"},"#
        let journey = try Scenario(json: Data(#"""
            {"id": "s00", "title": "snap", "steps": [
              {"op": "launch", "screen": "theme"}, {"op": "wait_ready"}, {"op": "settle", "seconds": 0.5},
              {"op": "click", "target": "theme.scheme.\#(scheme)"}, {"op": "settle", "seconds": 1}, \#(back)
              {"op": "settle", "seconds": 2}, {"op": "snap", "name": "window"}]}
            """#.utf8))
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("labdrive-snap-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        // Up before the arm starts, so its first frame and its glass see the same neutral.
        let backdrop = try Backdrop(scheme: scheme)
        defer { backdrop.close() }
        _ = try Runner.run(RunRequest(scenario: journey, arm: arm, id: name, frame: scheme), app: app, out: scratch, sampler: sampler)
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: scratch.appendingPathComponent("\(name)-window.png")).write(to: out)
        say("snap: \(out.path)")
    }
}
