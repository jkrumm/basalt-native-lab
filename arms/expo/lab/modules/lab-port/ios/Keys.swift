import UIKit

/// The two inputs React Native has no API for: a shake, and Cmd-K on a hardware keyboard.
enum Keys {
    /// Set once by the module before any input arrives, called on the main thread only.
    nonisolated(unsafe) static var send: ((String) -> Void)?
    @MainActor private static var listening = false

    @MainActor static func listen() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard !listening, let root = windows.first(where: \.isKeyWindow)?.rootViewController else { return }
        listening = true
        root.addKeyCommand(
            UIKeyCommand(title: "Search Cards", action: #selector(UIViewController.labSearch), input: "k", modifierFlags: .command))
    }
}

extension UIViewController {
    @objc fileprivate func labSearch() {
        Keys.send?("onSearchKey")
    }
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { Keys.send?("onShake") }
        super.motionEnded(motion, with: event)
    }
}
