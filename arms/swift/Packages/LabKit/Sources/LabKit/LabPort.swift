import Foundation

/// The launch arguments of the port (docs/PROTOCOL.md section 4): `--lab-reset`, `--lab-goto <screen>` and
/// `--lab-control <stall|ballast|input-delay>`. Anything else on the command line is the system's and is ignored.
public struct LabPort: Equatable, Sendable {
    public enum Control: String, Sendable {
        case stall, ballast
        case inputDelay = "input-delay"
    }

    public struct Failure: Error, Equatable, CustomStringConvertible {
        public let description: String
    }

    public var reset = false
    public var goto: LabScreen?
    public var control: Control?

    public init() {}

    /// The hello twin's ballast (PROTOCOL.md section 4): it opens no core, so it holds the control's 200 MiB itself,
    /// every byte written. Nothing without `--lab-control ballast`.
    public func twinBallast() -> Data? {
        control == .ballast ? Data(repeating: 0xA5, count: 200 * 1024 * 1024) : nil
    }

    /// Reads the arguments after the program name; `--flag value` and `--flag=value` both count.
    public init(arguments: [String]) throws {
        var rest = arguments[...]
        while let argument = rest.popFirst() {
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let flag = String(parts[0])
            func value() throws -> String {
                if parts.count == 2 { return String(parts[1]) }
                guard let next = rest.popFirst() else { throw Failure(description: "\(flag) needs a value") }
                return next
            }
            switch flag {
            case "--lab-reset":
                reset = true
            case "--lab-goto":
                let name = try value()
                guard goto == nil else { throw Failure(description: "--lab-goto given twice") }
                guard let screen = LabScreen(rawValue: name) else {
                    throw Failure(description: "--lab-goto: unknown screen \(name) (photos, board, reader, theme)")
                }
                goto = screen
            case "--lab-control":
                let name = try value()
                guard control == nil else { throw Failure(description: "--lab-control given twice") }
                guard let known = Control(rawValue: name) else {
                    throw Failure(description: "--lab-control: unknown control \(name) (stall, ballast, input-delay)")
                }
                control = known
            default:
                continue
            }
        }
    }
}
