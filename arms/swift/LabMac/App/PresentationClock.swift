import AppKit
import QuartzCore

/// Runs a block one `NSView.displayLink` tick after the model change that asked for it, so a signpost lands on the frame
/// that holds the change. With `everyFrame` set (the stall control) the link never pauses.
final class PresentationClock: NSObject {
    var everyFrame: (() -> Void)?

    private var link: CADisplayLink?
    private var pending: [() -> Void] = []

    func attach(to view: NSView?) {
        link?.invalidate()
        link = view?.displayLink(target: self, selector: #selector(tick))
        link?.add(to: .main, forMode: .common)
        link?.isPaused = pending.isEmpty && everyFrame == nil
    }

    func afterNextFrame(_ block: @escaping () -> Void) {
        pending.append(block)
        link?.isPaused = false
    }

    @objc private func tick() {
        everyFrame?()
        let due = pending
        pending = []
        for block in due { block() }
        link?.isPaused = pending.isEmpty && everyFrame == nil
    }
}
