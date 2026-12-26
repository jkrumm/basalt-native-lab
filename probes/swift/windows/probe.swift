// Three windows from one process, each with its own title and size.
import AppKit

_ = NSApplication.shared
let windows = (1...3).map { i -> NSWindow in
    let w = NSWindow(contentRect: NSRect(x: 100 * i, y: 100 * i, width: 300 + 20 * i, height: 200),
                     styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    w.title = "Probe \(i)"
    w.isReleasedWhenClosed = false
    w.orderFront(nil)
    return w
}
RunLoop.main.run(until: Date().addingTimeInterval(1))
let listed = NSApp.windows.filter(\.isVisible).map { "\($0.title) \(Int($0.frame.width))x\(Int($0.frame.height))" }
Probe.say("visible windows: \(listed.sorted().joined(separator: ", "))")
windows.forEach { $0.close() }
Probe.finish(listed.count == 3 ? 0 : 1)
