#if os(macOS)
  import Foundation

  /// Lab > Run Measurement: `runner` and `runner_args` of the arm file, read from the lab's repository (`LAB_REPO`, else
  /// `<lab home>/repo`). `LAB_RUNNER` replaces the program; a bare name is looked up in `<lab home>/bin`.
  struct Measurement: Equatable {
    struct Unavailable: Error {
      let reason: String
    }

    let program: URL
    let arguments: [String]

    init(home: URL, campaign: String, environment: [String: String]) throws {
      let root = environment["LAB_REPO"] ?? home.appending(path: "repo").path
      let armFile = URL(fileURLWithPath: root).appending(path: "arms/exact/arm.toml")
      try self.init(
        armFile: String(contentsOf: armFile, encoding: .utf8), home: home, root: root, campaign: campaign,
        environment: environment)
    }

    init(armFile: String, home: URL, root: String, campaign: String, environment: [String: String]) throws {
      guard let named = Self.strings(of: "runner", in: armFile).first else {
        throw Unavailable(reason: "the arm file names no runner")
      }
      let name = environment["LAB_RUNNER"].flatMap { $0.isEmpty ? nil : $0 } ?? named
      program = name.contains("/") ? URL(fileURLWithPath: name) : home.appending(path: "bin/\(name)")
      arguments = Self.strings(of: "runner_args", in: armFile).map {
        $0.replacingOccurrences(of: "{campaign}", with: campaign).replacingOccurrences(of: "{root}", with: root)
      }
    }

    func run(arm: String) throws {
      let process = Process()
      process.executableURL = program
      process.arguments = arguments
      process.environment = ProcessInfo.processInfo.environment.merging(["LAB_ARM": arm]) { $1 }
      try process.run()
    }

    /// The quoted strings of a top-level key.
    private static func strings(of key: String, in armFile: String) -> [String] {
      let topLevel = armFile.split(separator: "\n").prefix { !$0.hasPrefix("[") }
      let line = topLevel.first { $0.split(separator: "=").first?.trimmingCharacters(in: .whitespaces) == key }
      guard let value = line?.split(separator: "=", maxSplits: 1).last else { return [] }
      return value.matches(of: /"([^"]*)"/).map { String($0.output.1) }
    }
  }
#endif
