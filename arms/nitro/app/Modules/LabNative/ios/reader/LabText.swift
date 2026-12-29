internal import UIKit

/// The own text view of R1, R2, R4 and R5: a UITextView that does not scroll, so the list row is as tall as its text and
/// a selection spans every block of the row.
final class LabText: UITextView {
  static let gap: CGFloat = 8
  var blockColor = UIColor.clear { didSet { setNeedsLayout() } }
  /// Set while the current find hit still has to be reported to the list.
  var reveal: NSRange? { didSet { setNeedsLayout() } }
  var onReveal: ((Double) -> Void)?
  private var blocks: [NSRange] = []
  private var fills: [CALayer] = []

  init() {
    let storage = NSTextStorage()
    let manager = NSLayoutManager()
    let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
    container.widthTracksTextView = true
    manager.addTextContainer(container)
    storage.addLayoutManager(manager)
    super.init(frame: .zero, textContainer: container)
    isEditable = false
    isSelectable = true
    isScrollEnabled = false
    backgroundColor = .clear
    // A link keeps the run's token colour, not the tint.
    linkTextAttributes = [:]
    textContainerInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    textContainer.lineFragmentPadding = 0
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not used") }

  func show(_ text: NSAttributedString, blocks: [NSRange]) {
    self.blocks = blocks
    selectedRange = NSRange(location: 0, length: 0)
    attributedText = text
    setNeedsLayout()
  }

  private func rect(of range: NSRange) -> CGRect {
    let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    return layoutManager.boundingRect(forGlyphRange: glyphs, in: textContainer)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    paintBlocks()
    reportReveal()
  }

  private func paintBlocks() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    while fills.count < blocks.count {
      let fill = CALayer()
      fill.cornerRadius = 8
      layer.insertSublayer(fill, at: 0)
      fills.append(fill)
    }
    for (index, fill) in fills.enumerated() {
      fill.isHidden = index >= blocks.count || bounds.width == 0
      guard !fill.isHidden else { continue }
      let text = rect(of: blocks[index])
      fill.frame = CGRect(x: 0, y: text.minY - 4, width: bounds.width, height: text.height + 8)
      fill.backgroundColor = blockColor.cgColor
    }
    CATransaction.commit()
  }

  /// The list aligns a row as `offset = rowTop + (rowHeight - viewport) * alignment`; this solves it for the hit to sit a
  /// third below the top. A row no taller than the viewport is shown whole.
  private func reportReveal() {
    guard let range = reveal, bounds.width > 0, NSMaxRange(range) <= textStorage.length else { return }
    var cell: UIView? = superview
    while let view = cell, !(view is UICollectionViewCell) { cell = view.superview }
    guard let cell, let list = cell.superview as? UIScrollView, list.bounds.height > 0 else { return }
    reveal = nil
    let y = convert(rect(of: range).origin, to: cell).y
    let viewport = list.bounds.height
    let span = cell.bounds.height - viewport
    let alignment = span > 0 ? min(max((y - viewport / 3) / span, 0), 1) : 0
    // Out of this layout pass: the answer moves the list.
    DispatchQueue.main.async { [onReveal] in onReveal?(Double(alignment)) }
  }
}
