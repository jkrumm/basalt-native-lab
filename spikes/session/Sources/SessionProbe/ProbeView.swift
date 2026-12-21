import AppKit
import QuartzCore

/// Draws a moving bar and a frame counter; counts the key and click events it receives.
final class ProbeView: NSView {
    let bar = CALayer()
    let counter = CATextLayer()
    var keyCount = 0
    var clickCount = 0

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor(calibratedWhite: 0.12, alpha: 1).cgColor
        bar.backgroundColor = NSColor.systemOrange.cgColor
        bar.frame = CGRect(x: 0, y: 120, width: 48, height: 80)
        layer?.addSublayer(bar)
        counter.frame = CGRect(x: 16, y: 16, width: 360, height: 40)
        counter.fontSize = 28
        counter.foregroundColor = NSColor.white.cgColor
        counter.string = "frame 0"
        counter.contentsScale = 2
        layer?.addSublayer(counter)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func keyDown(with event: NSEvent) {
        if !event.isARepeat { keyCount += 1 }
    }

    override func mouseDown(with event: NSEvent) { clickCount += 1 }

    /// Moves the bar across the width in 2 s and bumps the counter: every frame differs from the last.
    func draw(frame n: Int) {
        // the implicit transaction: it commits at the end of the run-loop turn, after any stall in the callback
        CATransaction.setDisableActions(true)
        let span = max(bounds.width - bar.bounds.width, 1)
        let phase = Double(n % 240) / 240
        bar.frame.origin.x = span * phase
        counter.string = "frame \(n)"
    }
}
