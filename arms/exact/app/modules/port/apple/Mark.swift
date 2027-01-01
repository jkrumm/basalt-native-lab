import ExactAppModules

/// An empty view that Exact updates in the commit which shows a change, so the next frame is the one that holds it.
/// It posts `lab.ready` each time its screen becomes ready and `lab.presented` each time `reaction` moves.
final class Mark: LocalPort_PortMark {
  private let marker = MarkView()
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
  #if os(iOS)
    override func didMoveToWindow() {
      super.didMoveToWindow()
      if let window { InputDelay.hold(window) }
    }
  #endif
}
