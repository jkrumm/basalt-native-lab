import QuartzCore

/// Runs a block one `CADisplayLink` tick after the model change that asked for it, so a signpost lands on the frame that
/// holds the change. With `everyFrame` set (the stall control) the link never pauses.
final class PresentationClock: NSObject {
    var everyFrame: (() -> Void)? {
        didSet { link.isPaused = pending.isEmpty && everyFrame == nil }
    }

    private lazy var link: CADisplayLink = {
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        return link
    }()
    private var pending: [() -> Void] = []

    func afterNextFrame(_ block: @escaping () -> Void) {
        pending.append(block)
        link.isPaused = false
    }

    @objc private func tick() {
        everyFrame?()
        let due = pending
        pending = []
        for block in due { block() }
        link.isPaused = pending.isEmpty && everyFrame == nil
    }
}
