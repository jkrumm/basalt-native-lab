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
        try await Task.sleep(for: .seconds(2.5))
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        #expect(lines.count >= 1)
        #expect(lines.allSatisfy { $0.hasPrefix("{") })
    }

    @Test func imagesComeFromTheGroupAndDataStaysInTheApp() {
        let group = URL(fileURLWithPath: "/group", isDirectory: true)
        let paths = LabPaths.phone(arm: "swift-ios", environment: [:], dataset: datasetURL(container: group))
        #expect(paths.images.path == "/group/dataset/images")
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
