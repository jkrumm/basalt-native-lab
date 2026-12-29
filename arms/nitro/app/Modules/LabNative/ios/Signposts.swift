import os

/// The signposts of the port, in Points of Interest, each with its line in the results file.
enum Signposts {
    private static let signposter = OSSignposter(subsystem: "com.jkrumm.basaltlab", category: .pointsOfInterest)

    static func ready(_ screen: String) {
        signposter.emitEvent("lab.ready", "\(screen, privacy: .public)")
        Stamps.append("lab.ready")
        Footprint.appendSoon()
    }

    static func presented() {
        signposter.emitEvent("lab.presented")
        Stamps.append("lab.presented")
    }

    static func stall() {
        signposter.emitEvent("lab.stall")
        Stamps.append("lab.stall")
    }
}
