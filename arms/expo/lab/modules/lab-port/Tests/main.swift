// The line shapes harness/ios-runner/AGENTS.md reads, from the module's own writers, compiled for the Mac (mk/expo.mk).
import Foundation

let directory = URL.temporaryDirectory.appending(path: "lab-port-test-\(getpid())")
defer { try? FileManager.default.removeItem(at: directory) }
let results = directory.appending(path: "lab/results.jsonl")

func lines(_ url: URL) throws -> [String] {
    try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
}

func expect(_ condition: Bool, _ what: String) {
    guard !condition else { return }
    FileHandle.standardError.write(Data("lab-port test: \(what)\n".utf8))
    exit(1)
}

// Every launch starts the file over.
for _ in 1...2 {
    Stamps.start(to: results)
    for signpost in ["lab.ready", "lab.presented", "lab.stall"] { Stamps.append(signpost, to: results) }
    Stamps.flush()
}
let written = try lines(results)
let names = ["exec", "lab.ready", "lab.presented", "lab.stall"]
expect(written.count == names.count, "expected 4 lines, got \(written)")
for (line, name) in zip(written, names) {
    let shape = "^\\{\"signpost\":\"\(name)\",\"t\":[0-9]+\\.[0-9]\\}$"
    expect(line.range(of: shape, options: .regularExpression) != nil, "\(name) line is \(line)")
}

let footprint = directory.appending(path: "lab-footprint.jsonl")
try Footprint.append(to: footprint)
let sample = try lines(footprint)
expect(
    sample.count == 1 && sample[0].range(of: #"^\{"t":[0-9]+,"mib":[0-9]+\.[0-9]\}$"#, options: .regularExpression) != nil,
    "footprint lines are \(sample)")
print("lab-port test: ok")
