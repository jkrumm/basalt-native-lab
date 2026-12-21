// Minimal AppKit window: the stand-in for an arm in the delivery spike. It prints its own version and nothing else.
import AppKit

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.regular)

let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 360, height: 120),
    styleMask: [.titled, .closable],
    backing: .buffered,
    defer: false)
window.title = "Basalt Lab hello"
let label = NSTextField(labelWithString: "Basalt Lab hello \(version)")
label.font = .systemFont(ofSize: 20)
label.frame = NSRect(x: 20, y: 44, width: 320, height: 28)
window.contentView?.addSubview(label)
window.center()
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
app.run()
