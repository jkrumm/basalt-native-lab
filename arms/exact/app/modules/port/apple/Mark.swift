import ExactAppModules
import Foundation

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

/// An empty view that Exact updates in the commit which shows a change, so the next frame is the one that holds it.
/// It posts `lab.ready` each time its screen becomes ready and `lab.presented` each time `reaction` moves, and tells the
/// page the scale of its window (spec/comparability.md: read, never written down).
final class Mark: LocalPort_PortMark {
  private lazy var marker = MarkView { [weak self] scale in try? self?.emitScaled(scale) }
  private var isReady = false
  private var reaction: Double?

  override var view: ExactNativeView { marker }

  override func update(_ props: Props) {
    if let reaction, reaction != props.reaction {
      FrameClock.shared.afterNextFrame { Signal.presented.post() }
    }
    if props.ready, !isReady {
      let screen = props.screen
      FrameClock.shared.afterNextFrame { Signal.ready.post(screen) }
    }
    reaction = props.reaction
    isReady = props.ready
  }
}

private final class MarkView: ExactNativeView {
  private let scaled: (Double) -> Void

  init(scaled: @escaping (Double) -> Void) {
    self.scaled = scaled
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("Mark is built in code") }

  /// Not from inside the move: the page may answer the event by changing its views.
  private func report(_ scale: Double) {
    DispatchQueue.main.async { [scaled] in scaled(scale) }
  }

  #if os(iOS)
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let window else { return }
      InputDelay.hold(window)
      report(window.screen.scale)
    }
  #else
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let window { report(window.backingScaleFactor) }
    }

    override func viewDidChangeBackingProperties() {
      super.viewDidChangeBackingProperties()
      if let window { report(window.backingScaleFactor) }
    }
  #endif
}
