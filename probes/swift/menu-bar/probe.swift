// A status item with a title and a menu.
import AppKit

_ = NSApplication.shared
NSApp.setActivationPolicy(.accessory)
let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
item.button?.title = "Lab 3"
let menu = NSMenu()
menu.addItem(withTitle: "Open", action: nil, keyEquivalent: "")
menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
item.menu = menu
RunLoop.main.run(until: Date().addingTimeInterval(1))
Probe.say("status item title \"\(item.button?.title ?? "")\", visible \(item.isVisible), window \(item.button?.window != nil)")
Probe.say("menu: \(menu.items.map(\.title).joined(separator: ", "))")
Probe.finish()
