import ExactAppModules
import ExactModules

/// The twin has no core: the counts the shell waits for are none, at once.
final class LabModule: ExactModule {
  func open(context: CallContext, args: LocalLab_OpenArgs) async throws -> Opened {
    Opened(photos: 0, cards: 0, error: nil)
  }

  // Never asked: the twin's pages show no photo.
  func thumbPath(context: CallContext, args: LocalLab_ThumbPathStreamInput) -> AsyncStream<Thumb> {
    AsyncStream { $0.finish() }
  }

  func thumbPaths(context: CallContext, args: LocalLab_ThumbPathsStreamInput) -> AsyncStream<Thumbs> {
    AsyncStream { $0.finish() }
  }
}
