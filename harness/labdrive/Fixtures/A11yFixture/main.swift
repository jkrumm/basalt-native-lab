import AppKit

// The a11y walker's own test window: one button without a name (A1), one image without a description (A6) and one control of
// 20 pt (A11). Everything else must pass or not apply. Frames are in the content view's coordinates, origin bottom left.
let app = NSApplication.shared
app.setActivationPolicy(.regular)

let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "A11y Fixture"
window.isReleasedWhenClosed = false
window.setFrame(NSRect(x: 100, y: 100, width: 1280, height: 800), display: false)
let content = NSView(frame: NSRect(x: 0, y: 0, width: 1280, height: 772))

let unlabeled = NSButton(title: "", target: nil, action: nil)
unlabeled.bezelStyle = .regularSquare
unlabeled.frame = NSRect(x: 600, y: 660, width: 80, height: 40)

let picture = NSImageView(frame: NSRect(x: 440, y: 236, width: 400, height: 300))
picture.image = NSImage(size: picture.frame.size, flipped: false) { rect in
    NSColor.systemTeal.setFill()
    rect.fill()
    return true
}
picture.imageScaling = .scaleAxesIndependently
picture.setAccessibilityElement(true)
picture.setAccessibilityRole(.image)

let small = NSButton(title: "", target: nil, action: nil)
small.bezelStyle = .regularSquare
small.frame = NSRect(x: 630, y: 120, width: 20, height: 20)
small.setAccessibilityLabel("Small")

// Added in reading order, which is the order the tree lists them in.
for view in [unlabeled, picture, small] as [NSView] { content.addSubview(view) }
window.contentView = content
window.makeKeyAndOrderFront(nil)
app.activate()
app.run()
