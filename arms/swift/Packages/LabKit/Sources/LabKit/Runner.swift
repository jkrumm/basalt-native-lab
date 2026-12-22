import Foundation

/// The owner-lane runner of `Lab > Run Measurement`: the arm file's `runner` with `runner_args` (spec/arm-toml.md).
public struct Runner: Equatable, Sendable {
    public let program: String
    public let arguments: [String]

    /// The two top-level keys of an arm file; nil without a `runner`.
    public init?(armFile text: String) {
        var values: [String: String] = [:]
        for line in text.split(separator: "\n") {
            if line.hasPrefix("[") { break }
            guard let equals = line.firstIndex(of: "=") else { continue }
            values[line[..<equals].trimmingCharacters(in: .whitespaces)] =
                String(line[line.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
        }
        guard let quoted = values["runner"], let program = Self.strings(in: quoted).first else { return nil }
        self.program = program
        arguments = Self.strings(in: values["runner_args"] ?? "")
    }

    /// The quoted strings of a TOML string or one-line array of strings.
    private static func strings(in value: String) -> [String] {
        value.matches(of: /"([^"]*)"/).map { String($0.output.1) }
    }

    /// The command to start: `LAB_RUNNER` replaces the program; a bare name is looked up in `<home>/bin`; `{campaign}` and
    /// `{root}` (`LAB_REPO`, else `<home>/repo`) are filled in.
    public func command(home: URL, campaign: String, environment: [String: String]) -> (URL, [String]) {
        let name = environment["LAB_RUNNER"].flatMap { $0.isEmpty ? nil : $0 } ?? program
        let executable =
            name.contains("/") ? URL(fileURLWithPath: name) : home.appending(path: "bin/\(name)")
        let root = environment["LAB_REPO"] ?? home.appending(path: "repo").path
        let filled = arguments.map {
            $0.replacingOccurrences(of: "{campaign}", with: campaign).replacingOccurrences(of: "{root}", with: root)
        }
        return (executable, filled)
    }
}
