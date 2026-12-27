import Foundation
import Testing

@testable import LabKit

struct PortTests {
    @Test func readsBothSpellingsAndIgnoresTheRest() throws {
        let port = try LabPort(arguments: ["-psn_0", "--lab-reset", "--lab-goto", "board", "--lab-control=input-delay"])
        #expect(port.reset)
        #expect(port.goto == .board)
        #expect(port.control == .inputDelay)
        #expect(port.twinBallast() == nil)
        #expect(try LabPort(arguments: ["--lab-control=ballast"]).twinBallast()?.count == 200 * 1024 * 1024)
        #expect(try LabPort(arguments: []) == LabPort())
    }

    @Test(arguments: [
        ["--lab-goto"], ["--lab-goto", "nope"], ["--lab-control=nope"], ["--lab-goto=board", "--lab-goto=theme"],
    ])
    func refuses(arguments: [String]) {
        #expect(throws: LabPort.Failure.self) { try LabPort(arguments: arguments) }
    }
}

struct PathsTests {
    @Test func followsTheEnvironmentOfEveryArm() {
        let paths = LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": "/tmp/h", "LAB_DB": "/tmp/x.db"])
        #expect(paths.data.path == "/tmp/h/arms/swift-mac")
        #expect(paths.database.path == "/tmp/x.db")
        #expect(paths.images.path == "/tmp/h/dataset/images")
    }

    @Test func wipeTakesTheDatabaseAndTheCache() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let paths = LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path])
        try FileManager.default.createDirectory(at: paths.thumbnails, withIntermediateDirectories: true)
        try Data().write(to: paths.database)
        try paths.wipe()
        #expect(!FileManager.default.fileExists(atPath: paths.database.path))
        #expect(!FileManager.default.fileExists(atPath: paths.thumbnails.path))
    }
}

struct RunnerTests {
    @Test func fillsTheArmFilesCommand() throws {
        let file = """
            runner = "labdrive"
            runner_args = ["campaign", "--root", "{root}", "--campaign", "{campaign}"]
            [swift-ios]
            runner = "make"
            """
        let runner = try #require(Runner(armFile: file))
        let (program, arguments) = runner.command(
            home: URL(fileURLWithPath: "/h"), campaign: "owner-1", environment: [:])
        #expect(program.path == "/h/bin/labdrive")
        #expect(arguments == ["campaign", "--root", "/h/repo", "--campaign", "owner-1"])
    }
}

struct LibraryTests {
    @Test func opensTheSharedDataAsTheMenuShowsIt() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<7 { root.deleteLastPathComponent() }
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        var port = LabPort()
        port.reset = true
        let library = try LabLibrary.open(
            paths: LabPaths(arm: "swift-mac", environment: ["BASALT_LAB_HOME": home.path]), port: port,
            manifest: root.appending(path: "dataset/manifest.json"), reader: root.appending(path: "dataset/reader"))
        #expect(library.summary(cards: 800) == "10,000 photos, 800 cards")
    }

    @Test func groupsCountsAsTheMenuShowsThem() {
        #expect(LabLibrary.grouped(10_000) == "10,000")
        #expect(LabLibrary.grouped(800) == "800")
    }
}
