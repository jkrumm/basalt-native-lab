import AppKit
import CoreGraphics

/// Posts 50 key and 50 click events with CGEventPost; the window counts what arrives.
final class EventsProbe {
    var posted = 0
    var done = false

    func run(view: ProbeView, window: NSWindow, tap: String, pid: pid_t) {
        let src = CGEventSource(stateID: .hidSystemState)
        let frame = window.frame
        let primaryHeight = NSScreen.screens.first?.frame.height ?? frame.maxY
        let point = CGPoint(x: frame.midX, y: primaryHeight - frame.midY)
        DispatchQueue.global().async {
            func post(_ e: CGEvent?) {
                guard let e else { return }
                switch tap {
                case "session": e.post(tap: .cgSessionEventTap)
                case "pid": e.postToPid(pid)
                default: e.post(tap: .cghidEventTap)
                }
            }
            for _ in 0..<50 {
                post(CGEvent(keyboardEventSource: src, virtualKey: 0x00, keyDown: true))
                post(CGEvent(keyboardEventSource: src, virtualKey: 0x00, keyDown: false))
                self.posted += 1
                usleep(40_000)
            }
            for _ in 0..<50 {
                post(CGEvent(mouseEventSource: src, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left))
                post(CGEvent(mouseEventSource: src, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left))
                self.posted += 1
                usleep(40_000)
            }
            usleep(500_000)
            self.done = true
        }
    }
}
