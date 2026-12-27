// A bundled app that receives its own URL scheme from LaunchServices.
import AppKit

final class Delegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        Probe.say("received \(urls.map(\.absoluteString).joined(separator: ", "))")
        Probe.finish()
    }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Delegate()
app.delegate = delegate
DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
    Probe.say("no URL arrived")
    Probe.finish(1)
}
app.run()
