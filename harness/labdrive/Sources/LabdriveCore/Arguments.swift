/// A command line split into positionals and `--name value` options; a verb names the options it takes.
public struct Arguments: Equatable, Sendable {
    public let positionals: [String]
    private let options: [String: String]

    /// `flags` stand alone, `options` take a value.
    public init(_ arguments: [String], options known: Set<String>, flags: Set<String> = []) throws {
        var found: [String: String] = [:], rest: [String] = []
        var i = 0
        while i < arguments.count {
            let word = arguments[i]
            i += 1
            guard word.hasPrefix("--") else { rest.append(word); continue }
            let name = String(word.dropFirst(2))
            guard found[name] == nil else { throw LabError.usage("\(word) given twice") }
            if flags.contains(name) { found[name] = ""; continue }
            guard known.contains(name) else { throw LabError.usage("unknown option \(word)") }
            guard i < arguments.count else { throw LabError.usage("\(word) needs a value") }
            found[name] = arguments[i]
            i += 1
        }
        positionals = rest
        options = found
    }

    public subscript(name: String) -> String? { options[name] }
    public func has(_ flag: String) -> Bool { options[flag] != nil }

    public func required(_ name: String) throws -> String {
        guard let v = options[name], !v.isEmpty else { throw LabError.usage("--\(name) is required") }
        return v
    }

    public func lane() throws -> Lane {
        let name = try required("lane")
        guard let lane = Lane(rawValue: name) else { throw LabError.usage("--lane is agent or owner") }
        return lane
    }
}
