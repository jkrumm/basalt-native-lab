import UIKit

/// The system draws a typed character itself, so `lab.presented` hangs on that draw and the input-delay control holds it
/// back here, on the main thread (spec/comparability.md). The field is the card's title (B3), found by its testID; every
/// other field's visible reaction is a list JavaScript redraws, which `react` stamps.
@MainActor
enum Typing {
    private static var delayed = false
    private static var observer: (any NSObjectProtocol)?

    static func observe(delayed: Bool) {
        self.delayed = delayed
        guard observer == nil else { return }
        // No queue: the block runs inside the post, on the main thread, before the frame with the character is committed.
        observer = NotificationCenter.default.addObserver(
            forName: UITextField.textDidChangeNotification, object: nil, queue: nil
        ) { note in
            guard let field = note.object as? UITextField else { return }
            MainActor.assumeIsolated { textDidChange(field) }
        }
    }

    private static func textDidChange(_ field: UITextField) {
        guard field.accessibilityIdentifier == "board-title-input" else { return }
        if delayed { Thread.sleep(forTimeInterval: 0.05) }
        Clock.shared.afterNextFrame { Signposts.presented() }
    }
}
