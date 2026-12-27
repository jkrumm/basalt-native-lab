// One string with emoji, right-to-left and CJK, laid out by the system at a large size.
import AppKit

let string = "Grüße 👩‍👩‍👧 שלום مرحبا 日本語"
let label = NSTextField(labelWithString: string)
label.font = .systemFont(ofSize: 40)
label.textColor = .black
label.sizeToFit()
let window = NSWindow(contentRect: label.bounds, styleMask: .borderless, backing: .buffered, defer: false)
window.backgroundColor = .white
window.contentView = label
let rep = label.bitmapImageRepForCachingDisplay(in: label.bounds)!
label.cacheDisplay(in: label.bounds, to: rep)
Probe.png(rep.cgImage!)
Probe.say("NSTextField drew: \(string)")
Probe.say("accessibility value: \(label.accessibilityValue() ?? "")")
Probe.finish()
