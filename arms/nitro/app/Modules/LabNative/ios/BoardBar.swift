internal import ObjectiveC
internal import UIKit

/// B6 and B4: the Board's bar buttons, on the navigation item `Header` set up. Cmd-K is the search's key, as on the Mac.
enum BoardBar {
  static func install(onUndo: @escaping () -> Void, onRedo: @escaping () -> Void, onSearch: @escaping () -> Void) {
    guard let controller = Header.shownController() else {
      FileHandle.standardError.write(Data("lab: board bar: no navigation bar on show\n".utf8))
      return
    }
    func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> UIBarButtonItem {
      let item = UIBarButtonItem(image: UIImage(systemName: symbol), primaryAction: UIAction { _ in action() })
      item.accessibilityLabel = label
      return item
    }
    let item = controller.navigationItem
    item.leftBarButtonItems = [button("arrow.uturn.backward", "Undo", onUndo), button("arrow.uturn.forward", "Redo", onRedo)]
    let kept = (item.rightBarButtonItems ?? []).filter { $0.accessibilityLabel != "Search Cards" }
    item.rightBarButtonItems = kept + [button("magnifyingglass", "Search Cards", onSearch)]
    Bars.style(item)
    searchKeys.setObject(Closure(onSearch), forKey: controller)
    let command = UIKeyCommand(input: "k", modifierFlags: .command, action: #selector(UIViewController.labSearchCards))
    if controller.keyCommands?.contains(where: { $0.action == command.action }) != true {
      controller.addKeyCommand(command)
    }
  }

  static let searchKeys = NSMapTable<UIViewController, Closure>.weakToStrongObjects()

  final class Closure {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
  }
}

extension UIViewController {
  @objc fileprivate func labSearchCards() {
    BoardBar.searchKeys.object(forKey: self)?.run()
  }
}
