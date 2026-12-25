/// Why something did not happen. The case decides the exit code and how a campaign files the run.
public enum LabError: Error, Equatable, CustomStringConvertible {
    /// Wrong arguments, a bad file: exit 2.
    case usage(String)
    /// The run went wrong on the arm's side: exit 1.
    case failed(String)
    /// This host or arm cannot run it now: exit 3, a "not run" cell.
    case notRun(String)

    /// A lane that ran to its end and is short of cells or controls: exit 4, what it has is recorded.
    case short(String)

    public var exitCode: Int32 {
        switch self {
        case .usage: 2
        case .failed: 1
        case .notRun: 3
        case .short: 4
        }
    }

    /// The bare reason, as a results line holds it.
    public var reason: String {
        switch self {
        case .usage(let why), .failed(let why), .notRun(let why), .short(let why): why
        }
    }

    public var description: String {
        if case .notRun = self { "not run (\(reason))" } else { reason }
    }
}
