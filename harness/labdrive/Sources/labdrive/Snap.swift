import Foundation
import LabdriveCore

/// One screen in one scheme as a PNG. The port has no scheme argument, so the Theme screen sets it, as a person would.
enum Snap {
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
        _ = try Runner.run(RunRequest(scenario: journey, arm: arm, id: name), app: app, out: scratch, sampler: sampler)
        try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contentsOf: scratch.appendingPathComponent("\(name)-window.png")).write(to: out)
        say("snap: \(out.path)")
    }
}
