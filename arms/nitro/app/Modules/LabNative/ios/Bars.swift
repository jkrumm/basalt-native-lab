internal import UIKit

/// T4 on the system's navigation bars: `nitro-ui-navigation` 0.8.0 has no appearance option, so solid is set on UIKit's
/// own. The tab bar is left alone: spec/PARITY.md says why.
enum Bars {
  /// Main thread only, as every call of the port.
  private nonisolated(unsafe) static var color: UIColor?

  /// One screen's bar as UIKit draws it: its fill and the capsules around the search field and bar buttons. Whoever
  /// puts an item on a bar calls this after it.
  static func style(_ item: UINavigationItem) {
    let appearance = color.map(opaque)
    item.standardAppearance = appearance
    item.scrollEdgeAppearance = appearance
    item.searchController?.searchBar.searchTextField.backgroundColor = color
    if #available(iOS 26.0, *) {
      for button in (item.leftBarButtonItems ?? []) + (item.rightBarButtonItems ?? []) {
        button.hidesSharedBackground = color != nil
      }
    }
  }

  private static func opaque(_ color: UIColor) -> UINavigationBarAppearance {
    let appearance = UINavigationBarAppearance()
    appearance.configureWithOpaqueBackground()
    appearance.backgroundColor = color
    return appearance
  }

  /// `color` fills the bars; nil gives them back the system's glass.
  static func solid(_ color: UIColor?) {
    self.color = color
    var pending = [Header.window?.rootViewController].compactMap { $0 }
    while let controller = pending.popLast() {
      pending += controller.children
      // Every screen on a stack, the covered ones too: each keeps its own appearance.
      if let stack = controller as? UINavigationController {
        for screen in stack.viewControllers { style(screen.navigationItem) }
      }
    }
  }
}
