internal import NitroLayout
internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridLabTextView: HybridLabTextViewSpec {
  typealias AllowedChildrenType = Never

  let view: UIView
  private let text: LabText
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  private var textChanged = false
  private var marksChanged = false

  override init() throws {
    let text = LabText()
    self.text = text
    view = text
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let available = widthMode == NLMeasureUndefined ? CGFloat.greatestFiniteMagnitude : CGFloat(width)
      let size = text.sizeThatFits(CGSize(width: available, height: .greatestFiniteMagnitude))
      return NLSize(
        width: widthMode == NLMeasureExactly ? width : Float(size.width),
        height: heightMode == NLMeasureExactly ? height : Float(size.height.rounded(.up)))
    })
    try super.init()
  }

  var runs: [LabRun] = [] { didSet { textChanged = true } }
  var marks: [Double] = [] { didSet { marksChanged = marksChanged || marks != oldValue } }
  var current: Double = -1 { didSet { marksChanged = marksChanged || current != oldValue } }
  var jump: Double = 0 { didSet { marksChanged = marksChanged || jump != oldValue } }
  var markColor: Double = 0 { didSet { marksChanged = marksChanged || markColor != oldValue } }
  var currentColor: Double = 0 { didSet { marksChanged = marksChanged || currentColor != oldValue } }
  var blockColor: Double = 0 { didSet { text.blockColor = (try? UIColor(rgba: blockColor)) ?? .clear } }
  var onReveal: (any Callback<Double, Void>)? {
    didSet {
      let callback = onReveal
      text.onReveal = { alignment in
        do { try callback?.callSync(alignment) } catch {
          FileHandle.standardError.write(Data("lab: reveal: \(error)\n".utf8))
        }
      }
    }
  }

  func afterUpdate() throws {
    guard textChanged || marksChanged else { return }
    let (string, blocks) = try attributed()
    let ranges = stride(from: 0, to: marks.count - 1, by: 2).map {
      NSRange(location: Int(marks[$0]), length: Int(marks[$0 + 1]))
    }
    for (index, range) in ranges.enumerated() where NSMaxRange(range) <= string.length {
      string.addAttribute(
        .backgroundColor, value: try UIColor(rgba: index == Int(current) ? currentColor : markColor), range: range)
    }
    let moved = marksChanged
    text.show(string, blocks: blocks)
    text.reveal = moved && ranges.indices.contains(Int(current)) ? ranges[Int(current)] : text.reveal
    if textChanged { layoutNode.markDirty() }
    textChanged = false
    marksChanged = false
  }

  private func attributed() throws -> (NSMutableAttributedString, [NSRange]) {
    let string = NSMutableAttributedString()
    var blocks: [NSRange] = []
    var inBlock = false
    for run in runs {
      let paragraph = NSMutableParagraphStyle()
      paragraph.headIndent = run.indent
      paragraph.firstLineHeadIndent = run.indent - run.hang
      paragraph.tailIndent = run.block ? -8 : 0
      paragraph.lineSpacing = run.font == .codeblock ? 1 : 3
      if run.font == .gap {
        paragraph.lineSpacing = 0
        paragraph.maximumLineHeight = LabText.gap
      }
      var attributes: [NSAttributedString.Key: Any] = [
        .font: Self.font(run.font),
        .foregroundColor: try UIColor(rgba: run.color),
        .paragraphStyle: paragraph,
      ]
      if let fill = run.fill { attributes[.backgroundColor] = try UIColor(rgba: fill) }
      if let link = run.link, let url = URL(string: link) { attributes[.link] = url }
      let start = string.length
      string.append(NSAttributedString(string: run.text, attributes: attributes))
      if run.block {
        if inBlock { blocks[blocks.count - 1].length = string.length - blocks[blocks.count - 1].location }
        else { blocks.append(NSRange(location: start, length: string.length - start)) }
      }
      inBlock = run.block
    }
    return (string, blocks)
  }

  private static func font(_ font: LabFont) -> UIFont {
    switch font {
    case .body: return .systemFont(ofSize: 16)
    case .strong: return .systemFont(ofSize: 16, weight: .semibold)
    case .emphasis: return .italicSystemFont(ofSize: 16)
    case .code: return .monospacedSystemFont(ofSize: 14, weight: .regular)
    case .codeblock: return .monospacedSystemFont(ofSize: 12, weight: .regular)
    case .h1: return .systemFont(ofSize: 28, weight: .bold)
    case .h2: return .systemFont(ofSize: 22, weight: .bold)
    case .h3: return .systemFont(ofSize: 18, weight: .semibold)
    case .gap: return .systemFont(ofSize: 6)
    }
  }
}
