import AppKit

/// Every probe writes its proof beside its source: `proof.txt` and, where there is a picture, `proof.png`.
enum Probe {
    static let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    static let fixtures = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
    static var lines: [String] = []

    static func say(_ line: String) {
        lines.append(line)
        print(line)
    }

    static func png(_ image: CGImage, _ name: String = "proof.png") {
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        try! data.write(to: dir.appendingPathComponent(name))
    }

    static func finish(_ code: Int32 = 0) -> Never {
        try! (lines.joined(separator: "\n") + "\n").write(to: dir.appendingPathComponent("proof.txt"), atomically: true,
                                                        encoding: .utf8)
        exit(code)
    }
}
