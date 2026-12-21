import Foundation
import Testing
@testable import LabdriveCore

let repoRoot = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../..").standardizedFileURL

@Suite struct TomlTests {
    @Test func readsWhatArmFilesUse() throws {
        let t = try Toml.parse(#"""
            # a comment
            id = "x"            # PROTOCOL.md
            n = -1.5
            on = true
            pins = { xcode = "27.1", tauri-build = '3.0' }
            [targets]
            photos.grid = [0, 0.1,
              1, 0.5] # multi-line
            "photos.cell" = [0.2, 0.3]
            [testability]
            tree = "a # b \"c\""
            """#)
        #expect(t["id"] == .string("x"))
        #expect(t["n"] == .number(-1.5))
        #expect(t["on"] == .bool(true))
        #expect(t["pins"]?.table?["tauri-build"] == .string("3.0"))
        #expect(t["targets"]?.table?["photos"]?.table?["grid"]?.numbers == [0, 0.1, 1, 0.5])
        #expect(t["targets"]?.table?["photos.cell"]?.numbers == [0.2, 0.3])
        #expect(t["testability"]?.table?["tree"] == .string("a # b \"c\""))
    }

    @Test(arguments: ["a = ", "a = 1\na = 2", "a = \"x", "a = 1 b", "[[t]]", "[t]\n[t]", "a = [1 2]", "= 1", "a = nan"])
    func refuses(_ text: String) { #expect(throws: LabError.self) { try Toml.parse(text) } }
}

@Suite struct ArmFileTests {
    static let base = "id = \"a\"\nplatform = \"macos\"\nbundle_id = \"b\"\napp_path = \"p/A.app\"\n"

    @Test func appWinsOverAppPath() throws {
        #expect(try Arm(toml: Self.base).app == "p/A.app")
        #expect(try Arm(toml: "app = \"q/B.app\"\n" + Self.base).app == "q/B.app")
    }

    @Test func familyHasNoDefault() throws {
        #expect(try Arm(toml: Self.base).problem != nil)
        let cef = try Arm(toml: "family = \"cef\"\n" + Self.base)
        #expect(cef.family == .cef && cef.problem == nil)
        #expect(throws: LabError.self) { try Arm(toml: "family = \"x\"\n" + Self.base) }
    }

    @Test func aTargetIsKnownAndInsideTheWindow() throws {
        let arm = try Arm(toml: Self.base + "[targets]\nphotos.grid = [0.2, 0.1, 0.8, 0.9]\nphotos.cell = [0.3, 0.2]")
        let center = try arm.region(.named("photos.grid")).center
        #expect(abs(center.x - 0.6) < 1e-9 && abs(center.y - 0.55) < 1e-9)
        #expect(try arm.region(.named("photos.cell")).isPoint)
        #expect(throws: LabError.notRun("arm.toml of a places no target board.card")) { try arm.region(.named("board.card")) }
        for bad in ["photos.gird = [0, 0]", "photos.grid = [0.5, 0, 0.6, 1]", "photos.grid = [1]", "photos.grid = \"x\"", "photos.grid = [0, 0, 0, 1]"] {
            #expect(throws: LabError.self) { try Arm(toml: Self.base + "[targets]\n" + bad) }
        }
    }

    @Test func theArmsOfThisCheckoutLoad() throws {
        let arms = try ArmCatalog.load(root: repoRoot)
        #expect(arms.contains { $0.platform == "macos" })
        #expect(try ArmCatalog.select("all", from: arms).allSatisfy { $0.platform == "macos" })
        #expect(throws: LabError.self) { try ArmCatalog.select("nope", from: arms) }
    }

    @Test func findsAnArmOneDirectoryDown() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for (dir, id) in [("one", "x"), ("two/sub", "y")] {
            let at = root.appendingPathComponent("arms/" + dir)
            try FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
            try Self.base.replacingOccurrences(of: "\"a\"", with: "\"\(id)\"").write(to: at.appendingPathComponent("arm.toml"), atomically: true, encoding: .utf8)
        }
        #expect(try ArmCatalog.load(root: root).map(\.id).sorted() == ["x", "y"])
    }

    /// The document is where an arm's author looks a name up.
    @Test func everyTargetIsDocumented() throws {
        let doc = try String(contentsOf: repoRoot.appendingPathComponent("spec/arm-toml.md"), encoding: .utf8)
        let rows = Set(doc.matches(of: /(?m)^\| `([a-z0-9.]+)` \|/).map { String($0.1) }.filter { $0.contains(".") })
        #expect(rows == TargetName.all)
    }
}
