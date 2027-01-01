import Foundation

/// The launch arguments of the port: `--lab-reset`, `--lab-goto <screen>` and `--lab-control <control>`, as
/// `--flag value` or `--flag=value`. Anything else belongs to the system or to Exact.
struct LaunchArguments: Equatable {
  enum Control: String, CaseIterable {
    case stall, ballast
    case inputDelay = "input-delay"
  }

  struct Invalid: Error, Equatable {
    let reason: String
  }

  static let screens = ["photos", "board", "reader", "theme"]

  private(set) var reset = false
  private(set) var goto: String?
  private(set) var control: Control?

  /// Reads the arguments after the program name.
  init(_ arguments: [String]) throws {
    var rest = arguments[...]
    while let argument = rest.popFirst() {
      let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
      let flag = String(parts[0])
      func value() throws -> String {
        if parts.count == 2 { return String(parts[1]) }
        guard let next = rest.popFirst() else { throw Invalid(reason: "\(flag) needs a value") }
        return next
      }
      switch flag {
      case "--lab-reset":
        reset = true
      case "--lab-goto":
        let name = try value()
        guard goto == nil else { throw Invalid(reason: "--lab-goto given twice") }
        guard Self.screens.contains(name) else {
          throw Invalid(reason: "--lab-goto: unknown screen \(name)")
        }
        goto = name
      case "--lab-control":
        let name = try value()
        guard control == nil else { throw Invalid(reason: "--lab-control given twice") }
        guard let known = Control(rawValue: name) else {
          throw Invalid(reason: "--lab-control: unknown control \(name)")
        }
        control = known
      default:
        continue
      }
    }
  }
}
