import Foundation
import os

/// The signposts of the port, in Points of Interest so the harness and Instruments see them. Each is also a line of
/// `Stamps`: the drivers read that, because the live signpost stream needs an administrator.
public enum Signposts {
    private static let signposter = OSSignposter(subsystem: "com.jkrumm.basaltlab", category: .pointsOfInterest)

    /// `lab.ready`: the first frame of `screen` with its content.
    public static func ready(_ screen: LabScreen) {
        signposter.emitEvent("lab.ready", "\(screen.rawValue, privacy: .public)")
        stamp("lab.ready")
    }

    /// `lab.stall`: the stall control forced a stall.
    public static func stall() {
        signposter.emitEvent("lab.stall")
        stamp("lab.stall")
    }

    /// `lab.presented`: the frame with the reaction to the last input.
    public static func presented() {
        signposter.emitEvent("lab.presented")
        stamp("lab.presented")
    }

    #if os(iOS)
        private static func stamp(_ name: String) { Stamps.append(name) }
    #else
        private static let driverFile = ProcessInfo.processInfo.environment["LAB_SIGNPOSTS"]
            .map { URL(fileURLWithPath: $0) }

        private static func stamp(_ name: String) {
            if let driverFile { Stamps.append(name, to: driverFile) }
        }
    #endif
}
