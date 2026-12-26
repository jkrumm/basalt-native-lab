// The system's share menu for one file: what the picker would offer.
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
Probe.finish(services.isEmpty && names.isEmpty ? 1 : 0)
