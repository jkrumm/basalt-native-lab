import Foundation

/// One flag per probe. The per-second log line (lock flag, occlusion, display-link rate) is always on.
struct Options {
    var duration = 60.0        // --duration <s>: total run time
    var log: String?           // --log <file>: also write the log here
    var events = false         // --events: post 50 key + 50 click CGEvents and count them in the window
    var eventsAt = 10.0        // --events-at <s>
    var eventsTap = "hid"      // --events-tap hid|session|pid
    var capture = false        // --capture: ScreenCaptureKit stream of this window
    var captureAt = 25.0       // --capture-at <s>
    var captureSecs = 20.0     // --capture-secs <s>
    var stall = false          // --stall: block the main thread 40 ms every 60 display-link frames
    var stallSecs = 30.0       // --stall-secs <s>: how long the stalls run
    var once = false           // --once: 4 s state report for doctor, no probes

    static func parse(_ args: [String]) -> Options {
        var o = Options()
        var i = 1
        func next() -> String { i += 1; return i < args.count ? args[i] : "" }
        while i < args.count {
            switch args[i] {
            case "--duration": o.duration = Double(next()) ?? o.duration
            case "--log": o.log = next()
            case "--events": o.events = true
            case "--events-at": o.eventsAt = Double(next()) ?? o.eventsAt
            case "--events-tap": o.eventsTap = next()
            case "--capture": o.capture = true
            case "--capture-at": o.captureAt = Double(next()) ?? o.captureAt
            case "--capture-secs": o.captureSecs = Double(next()) ?? o.captureSecs
            case "--stall": o.stall = true
            case "--stall-secs": o.stallSecs = Double(next()) ?? o.stallSecs
            case "--once": o.once = true; o.duration = 4
            default: FileHandle.standardError.write(Data("unknown flag \(args[i])\n".utf8))
            }
            i += 1
        }
        return o
    }
}
