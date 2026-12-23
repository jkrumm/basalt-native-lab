import Foundation
import LabKit
import Testing

struct PortTests {
    @Test func footprintAppendsOneLineEachTime() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Footprint.append(to: file)
        try Footprint.append(to: file)
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 2)
        for line in lines {
            let row = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Double])
            #expect(try #require(row["t"]) > 0)
            #expect(try #require(row["mib"]) > 0)
        }
    }

    @Test func footprintSamplingStartsTheFileOverAndAddsALineASecond() async throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("stale\n".utf8).write(to: file)
        let sampler = Footprint.sample(to: file)
        defer { sampler.cancel() }
        // The sampler starts the file over, then writes a line a second: wait for a complete line, 30 seconds at most.
        let sampled = { () -> Bool in
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { return false }
            guard text.hasSuffix("\n"), !text.contains("stale") else { return false }
            return text.split(separator: "\n").allSatisfy { $0.hasPrefix("{") }
        }
        let deadline = ContinuousClock.now + .seconds(30)
        while !sampled(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        #expect(lines.count >= 1)
        #expect(lines.allSatisfy { $0.hasPrefix("{") })
    }

    @Test func stampsStartOverWithTheProcessStart() throws {
        let file = URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "results.jsonl")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        Stamps.start(to: file)
        Stamps.append("lab.presented", to: file)
        Stamps.start(to: file)
        Stamps.append("lab.ready", to: file)
        Stamps.flush()
        let rows = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map {
            try #require(try JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
        #expect(rows.compactMap { $0["signpost"] as? String } == ["exec", "lab.ready"])
        let times = rows.compactMap { $0["t"] as? Double }
        #expect(try #require(times.first) < #require(times.last))
    }

    @Test func imagesComeFromTheGroupAndDataStaysInTheApp() {
        let group = URL(fileURLWithPath: "/group", isDirectory: true)
        let paths = LabPaths.phone(arm: "swift-ios", environment: [:], dataset: datasetURL(container: group))
        #expect(paths.images.path == "/group/Library/dataset/images")
        #expect(paths.data.path.hasPrefix(URL.applicationSupportDirectory.path))
        // A reset removes the database and the thumbnails, never the dataset.
        #expect(!paths.database.path.hasPrefix("/group"))
        #expect(!paths.thumbnails.path.hasPrefix("/group"))
    }

    @Test func theHostDatasetOverridesTheGroup() {
        let paths = LabPaths.phone(
            arm: "swift-ios", environment: ["LAB_DATASET_DIR": "/host/images"],
            dataset: URL(fileURLWithPath: "/group/dataset"))
        #expect(paths.images.path == "/host/images")
    }
}
