import Foundation

/// Which processes are the arm (the sampler's `--family`).
public enum Family: String, Sendable { case single, cef, wry }

/// One arm as the harness reads it from its arm.toml (spec/arm-toml.md).
public struct Arm: Equatable, Sendable {
    public let id: String
    public let platform: String
    public let bundleID: String
    /// The built .app: `app`, else `app_path`; relative to the repo root.
    public let app: String
    /// Nil when the file does not say. There is no default: the wrong family is a wrong memory figure nobody would notice.
    public let family: Family?
    /// Set in a hello twin's file: the arm it is the floor of.
    public let helloOf: String?
    public let targets: [String: Region]
    public let testability: [String: String]

    public init(toml text: String) throws {
        let root = try Toml.parse(text)
        func required(_ key: String) throws -> String {
            guard let v = root[key]?.string, !v.isEmpty else { throw LabError.usage("\(key) is missing or not a string") }
            return v
        }
        id = try required("id")
        platform = try required("platform")
        guard ["macos", "ios"].contains(platform) else { throw LabError.usage("platform is macos or ios, not \(platform)") }
        bundleID = try required("bundle_id")
        helloOf = root["hello_of"]?.string
        app = try root["app"] == nil ? required("app_path") : required("app")
        if let f = root["family"] {
            guard let name = f.string, let known = Family(rawValue: name) else { throw LabError.usage("family is single, cef or wry") }
            family = known
        } else {
            family = nil
        }

        var places: [String: Region] = [:]
        for (name, value) in try Self.table(root, "targets") {
            guard TargetName.all.contains(name) else { throw LabError.usage("[targets] \(name) is no target of spec/arm-toml.md") }
            guard let numbers = value.numbers else { throw LabError.usage("[targets] \(name) is not an array of numbers") }
            do { places[name] = try Region(numbers) } catch { throw LabError.usage("[targets] \(name): \(error)") }
        }
        targets = places

        testability = try Self.table(root, "testability").mapValues { value in
            guard let command = value.string else { throw LabError.usage("[testability] holds command strings") }
            return command
        }
    }

    /// Flattens dotted keys: `photos.grid = [..]` and `"photos.grid" = [..]` are the same target.
    private static func table(_ root: [String: TomlValue], _ key: String) throws -> [String: TomlValue] {
        guard let value = root[key] else { return [:] }
        guard let table = value.table else { throw LabError.usage("\(key) is not a table") }
        func flatten(_ t: [String: TomlValue], _ prefix: String) -> [(String, TomlValue)] {
            t.flatMap { k, v in v.table.map { flatten($0, prefix + k + ".") } ?? [(prefix + k, v)] }
        }
        return Dictionary(flatten(table, ""), uniquingKeysWith: { first, _ in first })
    }

    /// Why the harness cannot measure this arm, or nil.
    public var problem: String? { family == nil ? "arm.toml of \(id) names no family (spec/arm-toml.md)" : nil }

    /// Why a full a11y walk of this arm cannot be recorded, or nil.
    public var walkProblem: String? {
        if let problem { return problem }
        let missing = A11y.missingTargets(targets.keys)
        return missing.isEmpty ? nil : "arm.toml of \(id) places no target \(missing.joined(separator: ", "))"
    }

    public func region(_ location: Location) throws -> Region {
        switch location {
        case .fixed(let region): return region
        case .named(let name):
            guard let region = targets[name] else { throw LabError.notRun("arm.toml of \(id) places no target \(name)") }
            return region
        }
    }

    /// The targets a scenario names that this arm does not place.
    public func missingTargets(for scenario: Scenario) -> [String] {
        scenario.targetNames.subtracting(targets.keys).sorted()
    }
}

/// Every arm file of a checkout: arms/<dir>/arm*.toml and arms/<dir>/<sub>/arm*.toml.
public enum ArmCatalog {
    public static func load(root: URL) throws -> [Arm] {
        let fm = FileManager.default
        let arms = root.appendingPathComponent("arms")
        func children(_ dir: URL) -> [URL] {
            ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey])) ?? []).sorted { $0.path < $1.path }
        }
        func isDirectory(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
        let dirs = children(arms).filter(isDirectory)
        let files = (dirs + dirs.flatMap { children($0).filter(isDirectory) }).flatMap(children)
            .filter { $0.lastPathComponent.hasPrefix("arm") && $0.pathExtension == "toml" }
        let loaded = try files.map { file -> Arm in
            do { return try Arm(toml: String(contentsOf: file, encoding: .utf8)) } catch { throw LabError.usage("\(file.path): \(error)") }
        }
        if let twice = Dictionary(grouping: loaded, by: \.id).first(where: { $0.value.count > 1 }) {
            throw LabError.usage("two arm files name the id \(twice.key)")
        }
        return loaded
    }

    /// The named Mac arms, or all of them for "all".
    public static func select(_ ids: String, from arms: [Arm]) throws -> [Arm] {
        let mac = arms.filter { $0.platform == "macos" }
        if ids == "all" { return mac }
        var picked: [Arm] = []
        for id in ids.split(whereSeparator: { ", ".contains($0) }).map(String.init) {
            guard let arm = mac.first(where: { $0.id == id }) else {
                throw LabError.usage("\(id) is no Mac arm (\(mac.map(\.id).joined(separator: ", ")))")
            }
            if !picked.contains(arm) { picked.append(arm) }
        }
        guard !picked.isEmpty else { throw LabError.usage("no arm named") }
        return picked
    }
}
