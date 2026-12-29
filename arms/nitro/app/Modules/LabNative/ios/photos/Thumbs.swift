internal import Foundation
internal import LabCore

/// Thumbnails off the main thread, which is also JavaScript's, at most `width` at a time. The newest request is served
/// first: a list asks for a cell as it comes on screen, so the visible cells go before those scrolled past. A cell that
/// leaves cancels what has not started.
final class Thumbs {
  struct Cancelled: Error {}

  private struct Key: Hashable {
    let id: String
    let pixelSize: UInt32
  }

  private struct Waiter {
    let owner: Int
    let continuation: CheckedContinuation<String, any Error>
  }

  private static let width = 4

  private let core: Core
  private let lock = NSLock()
  private var queued: [Key] = []
  private var waiting: [Key: [Waiter]] = [:]
  private var running = 0

  init(core: Core) {
    self.core = core
  }

  /// `owner` names who asks, so its cancel drops nobody else's request for the same file.
  func path(id: String, pixelSize: UInt32, owner: Int) async throws -> String {
    let key = Key(id: id, pixelSize: pixelSize)
    return try await withCheckedThrowingContinuation { continuation in
      lock.withLock {
        let asked = waiting[key] != nil
        waiting[key, default: []].append(Waiter(owner: owner, continuation: continuation))
        if !asked { queued.append(key) }
      }
      pump()
    }
  }

  func cancel(id: String, pixelSize: UInt32, owner: Int) {
    let key = Key(id: id, pixelSize: pixelSize)
    let dropped = lock.withLock { () -> [Waiter] in
      guard let index = queued.lastIndex(of: key), let waiters = waiting[key] else { return [] }
      let kept = waiters.filter { $0.owner != owner }
      if kept.isEmpty {
        queued.remove(at: index)
        waiting[key] = nil
      } else {
        waiting[key] = kept
      }
      return waiters.filter { $0.owner == owner }
    }
    for waiter in dropped { waiter.continuation.resume(throwing: Cancelled()) }
  }

  private func pump() {
    let next = lock.withLock { () -> Key? in
      guard running < Self.width, let key = queued.popLast() else { return nil }
      running += 1
      return key
    }
    guard let key = next else { return }
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let result = Result { try core.thumbPath(id: key.id, pixelSize: key.pixelSize) }
      let done = lock.withLock { () -> [Waiter] in
        running -= 1
        return waiting.removeValue(forKey: key) ?? []
      }
      for waiter in done { waiter.continuation.resume(with: result) }
      pump()
    }
    pump()
  }
}
