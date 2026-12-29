internal import UIKit

/// SH2: `nitro-ui-navigation` 0.8.0 has a title and no search field or bar button, so the port sets UIKit's own on the
/// navigation item of the screen on show.
enum Header {
  static func install(onSearch: @escaping (String) -> Void, onScheme: @escaping () -> Void, onContents: (() -> Void)?) {
    guard let item = shownItem() else { return }
    // The item keeps its field across focus changes, so typed text stays.
    guard !(item.searchController is Search) else { return Bars.style(item) }
    let search = Search(onSearch: onSearch)
    item.searchController = search
    item.preferredSearchBarPlacement = .stacked
    item.hidesSearchBarWhenScrolling = false
    let toggle = UIBarButtonItem(
      image: UIImage(systemName: "circle.lefthalf.filled"),
      primaryAction: UIAction { _ in onScheme() })
    toggle.accessibilityLabel = "Toggle Color Scheme"
    item.rightBarButtonItem = toggle
    if let onContents {
      let contents = UIBarButtonItem(
        image: UIImage(systemName: "list.bullet"), primaryAction: UIAction { _ in onContents() })
      contents.accessibilityLabel = "Table of Contents"
      item.leftBarButtonItem = contents
    }
    Bars.style(item)
  }

  static var window: UIWindow? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first
  }

  static func button(leading: Bool, title: String, symbol: String, label: String, onPress: @escaping () -> Void) {
    guard let item = shownItem() else { return }
    let action = UIAction(
      title: title, image: title.isEmpty ? UIImage(systemName: symbol) : nil) { _ in onPress() }
    let button = UIBarButtonItem(primaryAction: action)
    button.accessibilityLabel = label
    if leading { item.leftBarButtonItem = button } else { item.rightBarButtonItem = button }
    Bars.style(item)
  }

  private static func shownItem() -> UINavigationItem? {
    guard let item = shownController()?.navigationItem else {
      FileHandle.standardError.write(Data("lab: header: no navigation bar on show\n".utf8))
      return nil
    }
    return item
  }

  static func shownController() -> UIViewController? {
    window?.rootViewController.flatMap { shown(in: $0) }
  }

  /// The top screen of the deepest navigation controller on the visible path.
  private static func shown(in controller: UIViewController) -> UIViewController? {
    if let tabs = controller as? UITabBarController {
      return tabs.selectedViewController.flatMap { shown(in: $0) }
    }
    if let stack = controller as? UINavigationController {
      return stack.topViewController.map { shown(in: $0) ?? $0 }
    }
    return controller.children.lazy.compactMap { shown(in: $0) }.first
  }
}

private final class Search: UISearchController, UISearchResultsUpdating {
  private let onSearch: (String) -> Void
  private var last = ""

  init(onSearch: @escaping (String) -> Void) {
    self.onSearch = onSearch
    super.init(searchResultsController: nil)
    searchResultsUpdater = self
    obscuresBackgroundDuringPresentation = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not used") }

  func updateSearchResults(for searchController: UISearchController) {
    let text = searchBar.text ?? ""
    guard text != last else { return }
    last = text
    onSearch(text)
  }
}
