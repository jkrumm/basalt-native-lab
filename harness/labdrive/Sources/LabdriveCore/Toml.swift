import Foundation

/// The part of TOML the arm files use: tables, strings, numbers, booleans, arrays, inline tables, quoted and dotted keys.
/// Dates, multi-line strings and arrays of tables are refused, not guessed at.
public enum TomlValue: Equatable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([TomlValue])
    case table([String: TomlValue])

    public var string: String? { if case .string(let s) = self { s } else { nil } }
    public var table: [String: TomlValue]? { if case .table(let t) = self { t } else { nil } }
    public var numbers: [Double]? {
        guard case .array(let items) = self else { return nil }
        let found = items.compactMap { item -> Double? in if case .number(let n) = item { n } else { nil } }
        return found.count == items.count ? found : nil
    }
}

public enum Toml {
    public static func parse(_ text: String) throws -> [String: TomlValue] {
        var parser = Parser(text)
        return try parser.document()
    }
}

private struct Parser {
    private let chars: [Character]
    private var at = 0
    private var line = 1

    init(_ text: String) { chars = Array(text.replacingOccurrences(of: "\r\n", with: "\n")) }

    private var peek: Character? { at < chars.count ? chars[at] : nil }

    private func error(_ why: String) -> LabError { .usage("line \(line): \(why)") }

    @discardableResult
    private mutating func next() -> Character? {
        guard at < chars.count else { return nil }
        let c = chars[at]
        at += 1
        if c == "\n" { line += 1 }
        return c
    }

    private mutating func expect(_ c: Character) throws {
        guard peek == c else { throw error("expected '\(c)', found \(peek.map { "'\($0)'" } ?? "the end")") }
        next()
    }

    private mutating func skipSpace() { while peek == " " || peek == "\t" { next() } }

    private mutating func skipComment() { if peek == "#" { while let c = peek, c != "\n" { _ = c; next() } } }

    private mutating func skipBlank() {
        while true {
            skipSpace()
            skipComment()
            guard peek == "\n" else { return }
            next()
        }
    }

    mutating func document() throws -> [String: TomlValue] {
        var root: [String: TomlValue] = [:]
        var prefix: [String] = []
        var headers: Set<[String]> = []
        while true {
            skipBlank()
            guard let c = peek else { return root }
            if c == "[" {
                next()
                if peek == "[" { throw error("arrays of tables are not supported") }
                prefix = try keyPath()
                try expect("]")
                guard headers.insert(prefix).inserted else { throw error("table [\(prefix.joined(separator: "."))] appears twice") }
                try insert(.table([:]), at: prefix, into: &root)
            } else {
                let path = try keyPath()
                try expect("=")
                try insert(try value(), at: prefix + path, into: &root)
            }
            skipSpace()
            skipComment()
            guard peek == nil || peek == "\n" else { throw error("unexpected '\(peek!)' after the value") }
        }
    }

    /// Sets a value at a dotted path; a table header may open a table a dotted key already made.
    private func insert(_ value: TomlValue, at path: [String], into table: inout [String: TomlValue]) throws {
        let key = path[0]
        if path.count == 1 {
            if case .table(let new) = value, new.isEmpty, table[key]?.table != nil { return }
            guard table[key] == nil else { throw error("key \(key) appears twice") }
            table[key] = value
            return
        }
        var inner: [String: TomlValue] = [:]
        if let existing = table[key] {
            guard let t = existing.table else { throw error("\(key) is not a table") }
            inner = t
        }
        try insert(value, at: Array(path.dropFirst()), into: &inner)
        table[key] = .table(inner)
    }

    private mutating func keyPath() throws -> [String] {
        var path: [String] = []
        while true {
            skipSpace()
            path.append(try key())
            skipSpace()
            guard peek == "." else { return path }
            next()
        }
    }

    private mutating func key() throws -> String {
        if peek == "\"" || peek == "'" { return try quoted() }
        var out = ""
        while let c = peek, c.isASCII, c.isLetter || c.isNumber || c == "_" || c == "-" { out.append(c); next() }
        guard !out.isEmpty else { throw error("expected a key") }
        return out
    }

    private mutating func quoted() throws -> String {
        let quote = next()!
        var out = ""
        while let c = next() {
            if c == quote { return out }
            if c == "\n" { break }
            guard c == "\\", quote == "\"" else { out.append(c); continue }
            switch next() {
            case "n": out.append("\n")
            case "t": out.append("\t")
            case "\"": out.append("\"")
            case "\\": out.append("\\")
            default: throw error("unsupported escape in a string")
            }
        }
        throw error("a string is not closed")
    }

    private mutating func value() throws -> TomlValue {
        skipSpace()
        switch peek {
        case "\"", "'": return .string(try quoted())
        case "[": return try array()
        case "{": return try inlineTable()
        default: return try scalar()
        }
    }

    private mutating func scalar() throws -> TomlValue {
        var word = ""
        while let c = peek, c.isLetter || c.isNumber || "+-._:".contains(c) { word.append(c); next() }
        if word == "true" { return .bool(true) }
        if word == "false" { return .bool(false) }
        guard let first = word.first, first.isNumber || "+-.".contains(first),
              let n = Double(word.replacingOccurrences(of: "_", with: "")), n.isFinite
        else { throw error(word.isEmpty ? "expected a value" : "cannot read the value \(word)") }
        return .number(n)
    }

    private mutating func array() throws -> TomlValue {
        next()
        var items: [TomlValue] = []
        while true {
            skipBlank()
            if peek == "]" { next(); return .array(items) }
            items.append(try value())
            skipBlank()
            if peek == "," { next() } else if peek != "]" { throw error("expected ',' or ']' in an array") }
        }
    }

    private mutating func inlineTable() throws -> TomlValue {
        next()
        var table: [String: TomlValue] = [:]
        skipSpace()
        if peek == "}" { next(); return .table(table) }
        while true {
            let path = try keyPath()
            try expect("=")
            try insert(try value(), at: path, into: &table)
            skipSpace()
            if peek == "," { next(); continue }
            try expect("}")
            return .table(table)
        }
    }
}
