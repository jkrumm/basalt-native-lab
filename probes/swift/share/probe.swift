// The system's share picker for one file: the services it would offer, and the picker opened.
import AppKit

_ = NSApplication.shared
let url = Probe.fixtures.appendingPathComponent("page.pdf")
let picker = NSSharingServicePicker(items: [url])
let item = picker.standardShareMenuItem
let menu = item.submenu ?? NSMenu()
menu.update()
menu.delegate?.menuNeedsUpdate?(menu)
let names = menu.items.map(\.title).filter { !$0.isEmpty }
Probe.say("share item: \(item.title)")
Probe.say(names.isEmpty ? "services in the standard share item: none listed (it fills when the menu opens)"
                        : "services: \(names.joined(separator: ", "))")
// The query AppKit deprecated in macOS 13 still answers without opening a menu.
let services = NSSharingService.sharingServices(forItems: [url]).map(\.title)
Probe.say("services for page.pdf: \(services.isEmpty ? "none" : services.joined(separator: ", "))")
// Then open the picker itself from a window and list what AppKit put up: a locked console shows nothing to look at.
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 320, height: 200), styleMask: [.titled],
                      backing: .buffered, defer: false)
window.makeKeyAndOrderFront(nil)
picker.show(relativeTo: .zero, of: window.contentView!, preferredEdge: .minY)
RunLoop.current.run(until: Date(timeIntervalSinceNow: 3))
let shown = app.windows.filter(\.isVisible).map { String(describing: type(of: $0)) }
let opened = shown.contains { $0.contains("Popover") }
Probe.say("\(opened ? "picker shown" : "no picker window seen"); visible windows: \(shown.joined(separator: ", "))")
Probe.finish(opened && !services.isEmpty ? 0 : 1)
