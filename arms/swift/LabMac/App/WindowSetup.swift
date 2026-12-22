import AppKit
import SwiftUI

/// What SwiftUI has no modifier for: the window is not restorable (saved state costs 40 to 80 MB, after OpenBoard), opens
/// at the lab's 1280 x 800 points, and lends its display link to the presentation clock.
struct WindowSetup: NSViewRepresentable {
    let clock: PresentationClock

    final class Probe: NSView {
        var clock: PresentationClock?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            clock?.attach(to: window == nil ? nil : self)
            guard let window else { return }
            window.isRestorable = false
            window.setContentSize(.zero)
            window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: 1280, height: 800)), display: true)
            window.center()
        }
    }

    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.clock = clock
        return probe
    }

    func updateNSView(_ view: Probe, context: Context) {}
}
