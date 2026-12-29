internal import QuartzCore
internal import UIKit

/// `lab.ready` on Photos (spec/comparability.md): posted once `count` thumbnails on screen hold their decoded image.
/// NitroUI's image view tells JavaScript nothing when it does, so the port looks.
enum ReadyImages {
  static func post(_ screen: String, count: Int) {
    wait(screen, count: count, until: CACurrentMediaTime() + 60)
  }

  private static func wait(_ screen: String, count: Int, until deadline: CFTimeInterval) {
    Clock.shared.afterNextFrame {
      if shown() >= count {
        Clock.shared.afterNextFrame { Signposts.ready(screen) }
      } else if CACurrentMediaTime() < deadline {
        wait(screen, count: count, until: deadline)
      }
    }
  }

  private static func shown() -> Int {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    return windows.reduce(0) { $0 + images(in: $1, window: $1) }
  }

  private static func images(in view: UIView, window: UIWindow) -> Int {
    guard !view.isHidden else { return 0 }
    var count = 0
    // The renderer's image view; the system bars' own images are not thumbnails.
    if let image = view as? UIImageView, image.image?.isSymbolImage == false,
      String(describing: type(of: image)) == "CustomImageView",
      window.bounds.intersects(image.convert(image.bounds, to: window)) {
      count = 1
    }
    return view.subviews.reduce(count) { $0 + images(in: $1, window: window) }
  }
}
