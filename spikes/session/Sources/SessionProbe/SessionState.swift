import CoreGraphics
import Foundation

struct SessionState {
    var hasSession: Bool
    var locked: Bool
    var onConsole: Bool
}

/// The lock flag of the login session. Observed only, never changed.
func readSessionState() -> SessionState {
    guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else {
        return SessionState(hasSession: false, locked: false, onConsole: false)
    }
    let locked = (dict["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    let onConsole = (dict["kCGSSessionOnConsoleKey"] as? NSNumber)?.boolValue ?? false
    return SessionState(hasSession: true, locked: locked, onConsole: onConsole)
}
