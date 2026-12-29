internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// The native half of `LabBox` (see LabBox.nitro.ts). NitroUI 0.8.0 has pan and long press recognizers and no drag session,
/// menu or editing event, so this is UIKit's own drag, drop, context menu and text field notification on a NitroUI view.
final class HybridNativeLabBox: HybridNativeLabBoxSpec {
  typealias AllowedChildrenType = any View

  let view = LabBoxView(frame: .zero)
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var cardId: Double = 0 { didSet { view.cardId = cardId } }
  var moveTo: [String] = [] { didSet { view.moveTo = moveTo } }
  var inColumn: Double = 0 { didSet { view.inColumn = Int(inColumn) } }
  var goTo: Double = -1 { didSet { view.goTo = Int(goTo) } }

  var onDropCard: (any Callback<Double, Void>)? {
    didSet { view.onDropCard = onDropCard.map { callback in { id in Self.report { try callback.callSync(id) } } } }
  }
  var onMove: (any Callback<Double, Void>)? {
    didSet { view.onMove = onMove.map { callback in { column in Self.report { try callback.callSync(Double(column)) } } } }
  }
  var onDuplicate: (any Callback<(), Void>)? {
    didSet { view.onDuplicate = Self.plain(onDuplicate) }
  }
  var onDelete: (any Callback<(), Void>)? {
    didSet { view.onDelete = Self.plain(onDelete) }
  }
  var onEditEnd: (any Callback<String, Void>)? {
    didSet { view.onEditEnd = onEditEnd.map { callback in { text in Self.report { try callback.callSync(text) } } } }
  }
  var onReturn: (any Callback<(), Void>)? {
    didSet { view.onReturn = Self.plain(onReturn) }
  }

  private static func plain(_ callback: (any Callback<(), Void>)?) -> (() -> Void)? {
    callback.map { callback in { report { try callback.callSync() } } }
  }

  private static func report(_ call: () throws -> Void) {
    do {
      try call()
    } catch {
      FileHandle.standardError.write(Data("lab: callback: \(error)\n".utf8))
    }
  }
}

final class LabBoxView: UIView {
  var cardId: Double = 0 { didSet { installCard() } }
  var moveTo: [String] = [] { didSet { installMenu() } }
  var inColumn = 0
  var goTo = -1 {
    didSet {
      guard goTo >= 0 else { return }
      setNeedsLayout()
      if goTo != oldValue { scroll(animated: window != nil) }
    }
  }
  var onDropCard: ((Double) -> Void)? { didSet { installDrop() } }
  var onMove: ((Int) -> Void)?
  var onDuplicate: (() -> Void)?
  var onDelete: (() -> Void)?
  var onEditEnd: ((String) -> Void)? { didSet { observeEditing() } }
  var onReturn: (() -> Void)? { didSet { observeEditing() } }

  private var drag: UIDragInteraction?
  private var menu: UIContextMenuInteraction?
  private var drop: UIDropInteraction?
  private var observers: [any NSObjectProtocol] = []
  private weak var field: UITextField?
  private var returnAction: UIAction?

  override func layoutSubviews() {
    super.layoutSubviews()
    if goTo >= 0 { pager?.isPagingEnabled = true }
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  private var pager: UIScrollView? {
    subviews.lazy.compactMap { $0 as? UIScrollView }.first
  }

  private func scroll(animated: Bool) {
    guard let pager, pager.bounds.width > 0 else { return }
    let offset = CGPoint(x: CGFloat(goTo % 10) * pager.bounds.width, y: pager.contentOffset.y)
    pager.setContentOffset(offset, animated: animated)  }

  private func installCard() {
    guard cardId > 0, drag == nil else { return }
    let drag = UIDragInteraction(delegate: self)
    // Off by default on the iPhone.
    drag.isEnabled = true
    addInteraction(drag)
    self.drag = drag
    installMenu()
  }

  private func installMenu() {
    guard cardId > 0, !moveTo.isEmpty, menu == nil else { return }
    let menu = UIContextMenuInteraction(delegate: self)
    addInteraction(menu)
    self.menu = menu
  }

  private func installDrop() {
    guard onDropCard != nil, drop == nil else { return }
    let drop = UIDropInteraction(delegate: self)
    addInteraction(drop)
    self.drop = drop
  }

  private func observeEditing() {
    guard observers.isEmpty, onEditEnd != nil || onReturn != nil else { return }
    let center = NotificationCenter.default
    observers = [
      center.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: nil) { [weak self] note in
        MainActor.assumeIsolated { self?.began(note.object as? UITextField) }
      },
      center.addObserver(forName: UITextField.textDidEndEditingNotification, object: nil, queue: nil) { [weak self] note in
        MainActor.assumeIsolated { self?.ended(note.object as? UITextField) }
      },
    ]
  }

  private func began(_ started: UITextField?) {
    guard let started, started.isDescendant(of: self) else { return }
    if let returnAction { field?.removeAction(returnAction, for: .editingDidEndOnExit) }
    field = started
    started.returnKeyType = .done
    // An action on this event is also what makes Return end the editing.
    let action = UIAction { [weak self] _ in self?.onReturn?() }
    started.addAction(action, for: .editingDidEndOnExit)
    returnAction = action
  }

  private func ended(_ finished: UITextField?) {
    guard let finished, finished === field else { return }
    if let returnAction { finished.removeAction(returnAction, for: .editingDidEndOnExit) }
    returnAction = nil
    field = nil
    onEditEnd?(finished.text ?? "")
  }
}

extension LabBoxView: UIDragInteractionDelegate {
  func dragInteraction(_ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession) -> [UIDragItem] {
    guard cardId > 0 else { return [] }
    let item = UIDragItem(itemProvider: NSItemProvider(object: String(Int(cardId)) as NSString))
    item.localObject = cardId
    return [item]
  }
}

extension LabBoxView: UIDropInteractionDelegate {
  func dropInteraction(_ interaction: UIDropInteraction, canHandle session: any UIDropSession) -> Bool {
    onDropCard != nil && session.localDragSession?.items.first?.localObject is Double
  }

  func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: any UIDropSession) -> UIDropProposal {
    UIDropProposal(operation: .move)
  }

  func dropInteraction(_ interaction: UIDropInteraction, performDrop session: any UIDropSession) {
    guard let id = session.localDragSession?.items.first?.localObject as? Double else { return }
    onDropCard?(id)
  }
}

extension LabBoxView: UIContextMenuInteractionDelegate {
  func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint
  ) -> UIContextMenuConfiguration? {
    guard cardId > 0, !moveTo.isEmpty else { return nil }
    return UIContextMenuConfiguration(actionProvider: { [weak self] _ in self?.cardMenu() })
  }

  private func cardMenu() -> UIMenu {
    let columns = moveTo.enumerated().map { index, title in
      UIAction(title: title, attributes: index == inColumn ? .disabled : []) { [weak self] _ in self?.onMove?(index) }
    }
    return UIMenu(children: [
      UIMenu(title: "Move to", children: columns),
      UIAction(title: "Duplicate", image: UIImage(systemName: "plus.square.on.square")) { [weak self] _ in self?.onDuplicate?() },
      UIAction(title: "Delete", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
        self?.onDelete?()
      },
    ])
  }
}
