import QuartzCore

#if os(macOS)
  import AppKit
#endif

/// Runs a block on the display's tick after the change that asked for it, so a signal marks the frame that holds the
/// change. The link rests while nothing waits, except under the stall control.
@MainActor
final class FrameClock: NSObject {
  static let shared = FrameClock()

  private static let framesPerStall = 60
  private static let stallSeconds = 0.04

  private var pending: [() -> Void] = []
  private var frames = 0
  private var stalls = false
  private lazy var link: CADisplayLink? = makeLink()

  func afterNextFrame(_ block: @escaping () -> Void) {
    pending.append(block)
    link?.isPaused = false
  }

  /// `--lab-control stall`: blocks the main thread for 40 ms every 60 frames.
  func startStalls() {
    stalls = true
    link?.isPaused = false
  }

  @objc private func tick() {
    let due = pending
    pending = []
    for block in due { block() }
    if stalls { stallWhenDue() }
    link?.isPaused = pending.isEmpty && !stalls
  }

  private func stallWhenDue() {
    frames += 1
    guard frames.isMultiple(of: Self.framesPerStall) else { return }
    Signal.stall.post()
    let end = CACurrentMediaTime() + Self.stallSeconds
    while CACurrentMediaTime() < end {}
  }

  private func makeLink() -> CADisplayLink? {
    #if os(macOS)
      let screen = NSScreen.main ?? NSScreen.screens.first
      let link = screen?.displayLink(target: self, selector: #selector(tick))
    #else
      let link: CADisplayLink? = CADisplayLink(target: self, selector: #selector(tick))
    #endif
    link?.add(to: .main, forMode: .common)
    return link
  }
}
