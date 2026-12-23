import QuartzCore

/// Runs a block one `CADisplayLink` tick after the call that asked for it, so a signpost lands on the frame that holds the
/// change. Under the stall control the link never pauses, and every 60th tick blocks the main thread for 40 ms.
@MainActor
final class Clock: NSObject {
    static let shared = Clock()

    private lazy var link: CADisplayLink = {
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        return link
    }()
    private var pending: [() -> Void] = []
    private var frames: Int?

    func afterNextFrame(_ block: @escaping () -> Void) {
        pending.append(block)
        link.isPaused = false
    }

    func stall() {
        frames = 0
        link.isPaused = false
    }

    @objc private func tick() {
        if let count = frames {
            frames = count + 1
            if (count + 1).isMultiple(of: 60) {
                Thread.sleep(forTimeInterval: 0.04)
                Signposts.stall()
            }
        }
        let due = pending
        pending = []
        for block in due { block() }
        link.isPaused = pending.isEmpty && frames == nil
    }
}
