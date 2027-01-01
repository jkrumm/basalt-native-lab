import Foundation

#if os(macOS)
  import AppKit
#else
  import UIKit
#endif

/// `--lab-control input-delay`: holds an input 50 ms before the app sees it, so what it shows comes late too. A click is held
/// at the press of the button, which also holds its release.
@MainActor
enum InputDelay {
  nonisolated private static let seconds = 0.05

  #if os(macOS)
    private static var monitor: Any?

    static func start() {
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { event in
        Thread.sleep(forTimeInterval: seconds)
        return event
      }
    }
  #else
    private static var isOn = false

    /// The system's keyboard types past the app's window, so typed text is held where the field changed. No queue: the block
    /// runs inside the post, before the frame with the character is committed.
    static func start() {
      isOn = true
      for changed in [UITextField.textDidChangeNotification, UITextView.textDidChangeNotification] {
        NotificationCenter.default.addObserver(forName: changed, object: nil, queue: nil) { _ in
          Thread.sleep(forTimeInterval: seconds)
        }
      }
    }

    /// Holds the touches of a window.
    static func hold(_ window: UIWindow) {
      let held = window.gestureRecognizers?.contains { $0 is TouchHold } ?? false
      guard isOn, !held else { return }
      window.addGestureRecognizer(TouchHold(seconds: seconds))
    }

    private final class TouchHold: UIGestureRecognizer {
      private let seconds: TimeInterval

      init(seconds: TimeInterval) {
        self.seconds = seconds
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
      }

      override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        Thread.sleep(forTimeInterval: seconds)
        state = .failed
      }
    }
  #endif
}
