import os

/// The signposts of the port, in Points of Interest so the harness and Instruments see them.
public enum Signposts {
    private static let signposter = OSSignposter(subsystem: "com.jkrumm.basaltlab", category: .pointsOfInterest)

    /// `lab.ready`: the first frame of `screen` with its content.
    public static func ready(_ screen: LabScreen) {
        signposter.emitEvent("lab.ready", "\(screen.rawValue, privacy: .public)")
        #if os(iOS)
            Stamps.append("lab.ready")
        #endif
    }

    /// `lab.stall`: the stall control forced a stall.
    public static func stall() {
        signposter.emitEvent("lab.stall")
        #if os(iOS)
            Stamps.append("lab.stall")
        #endif
    }

    /// `lab.presented`: the frame with the reaction to the last input.
    public static func presented() {
        signposter.emitEvent("lab.presented")
        #if os(iOS)
            Stamps.append("lab.presented")
        #endif
    }
}
