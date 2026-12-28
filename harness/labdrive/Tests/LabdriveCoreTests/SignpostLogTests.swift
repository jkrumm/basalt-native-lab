import Foundation
import Testing

@testable import LabdriveCore

struct SignpostLogTests {
    private func log(_ text: String) throws -> SignpostLog {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("signposts-\(UUID().uuidString).jsonl")
        try Data(text.utf8).write(to: url)
        return SignpostLog(url: url)
    }

    @Test func readsWholeLinesInOrder() throws {
        let posts = try log("""
            {"signpost":"lab.ready","t":10.0}
            {"signpost":"lab.stall","t":20.5}
            {"signpost":"lab.stall","t":60.5}
            {"signpost":"lab.sta
            """)
        #expect(try posts.wait("lab.ready", after: 10.04, ms: 0) == 10.0)
        #expect(try posts.wait("lab.ready", after: 11, ms: 0) == nil)
        #expect(try posts.count("lab.stall", from: 0, to: 30) == 1)
        #expect(try posts.times("lab.stall") == [20.5, 60.5])
        #expect(posts.report() == "signposts of the arm: lab.ready lab.stall lab.stall")
    }

    @Test func aFileThatIsGoneIsNoEmptyAnswer() throws {
        let posts = try log("")
        #expect(try posts.count("lab.stall", from: 0, to: 1) == 0)
        try FileManager.default.removeItem(at: posts.url)
        #expect(throws: LabError.self) { try posts.count("lab.stall", from: 0, to: 1) }
    }
}
