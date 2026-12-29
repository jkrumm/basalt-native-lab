internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// P2: one photo that zooms between fit and 1:1. NitroUI 0.8.0 has no pinch recognizer and its `ScrollView` does not zoom.
final class HybridLabZoom: HybridLabZoomSpec {
  typealias AllowedChildrenType = Never

  let view = ZoomView()
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []

  var path: String? {
    didSet {
      if path != oldValue { view.load(path) }
    }
  }
  var zoomed: Bool { view.zoomScale > 1.001 }

  func toggle(x: Double, y: Double) throws {
    view.toggle(at: CGPoint(x: x, y: y))
  }

  func reset() throws {
    view.zoomScale = 1
  }
}

/// The image view holds the fitted size, so zoom 1 is fit and `actual` is one image pixel on one device pixel. A photo
/// smaller than the page has its 1:1 below fit.
final class ZoomView: UIScrollView, UIScrollViewDelegate {
  private let imageView = UIImageView()
  private var loading: Task<Void, Never>?
  private var fitted = CGSize.zero

  init() {
    super.init(frame: .zero)
    delegate = self
    addSubview(imageView)
    contentInsetAdjustmentBehavior = .never
    showsVerticalScrollIndicator = false
    showsHorizontalScrollIndicator = false
    bouncesZoom = false
    isScrollEnabled = false
    isAccessibilityElement = true
    accessibilityLabel = "Photo"
    accessibilityTraits = .image
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not used") }

  /// Decoded off the main thread.
  func load(_ path: String?) {
    loading?.cancel()
    zoomScale = 1
    imageView.image = nil
    fitted = .zero
    guard let path else { return }
    loading = Task { @MainActor [weak self] in
      let image = await Task.detached(priority: .userInitiated) {
        UIImage(contentsOfFile: path)?.preparingForDisplay()
      }.value
      guard !Task.isCancelled, let self else { return }
      imageView.image = image
      setNeedsLayout()
    }
  }

  private var actual: CGFloat {
    guard let image = imageView.image, fitted.width > 0 else { return 1 }
    let pixels = image.size.width * image.scale
    return pixels / traitCollection.displayScale / fitted.width
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let image = imageView.image, bounds.width > 0, bounds.height > 0, image.size.width > 0 else { return }
    let fit = min(bounds.width / image.size.width, bounds.height / image.size.height)
    let size = CGSize(width: image.size.width * fit, height: image.size.height * fit)
    if size != fitted {
      zoomScale = 1
      fitted = size
      imageView.frame = CGRect(origin: .zero, size: size)
      contentSize = size
      minimumZoomScale = min(1, actual)
      maximumZoomScale = max(1, actual)
    }
    centre()
  }

  /// A side shorter than the page stays centred.
  private func centre() {
    let x = max(0, (bounds.width - contentSize.width) / 2)
    let y = max(0, (bounds.height - contentSize.height) / 2)
    contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
  }

  /// Double tap: from fit to 1:1 around the point, else back to fit.
  func toggle(at point: CGPoint) {
    guard imageView.image != nil else { return }
    if abs(zoomScale - 1) > 0.001 {
      setZoomScale(1, animated: true)
      return
    }
    let target = actual
    let centre = imageView.convert(CGPoint(x: point.x + bounds.minX, y: point.y + bounds.minY), from: self)
    let size = CGSize(width: bounds.width / target, height: bounds.height / target)
    zoom(
      to: CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height),
      animated: true)
  }

  func viewForZooming(in scrollView: UIScrollView) -> UIView? {
    imageView
  }

  func scrollViewDidZoom(_ scrollView: UIScrollView) {
    // At fit the drag is the pager's.
    isScrollEnabled = zoomScale > 1.001
    centre()
  }
}
