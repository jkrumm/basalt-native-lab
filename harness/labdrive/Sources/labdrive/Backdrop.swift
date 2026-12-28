import AppKit
import LabdriveCore

/// A plain window of ours that a snap puts above the other apps' windows and under the arm. The arm's glass and its rounded
/// corners show this neutral, the same for every arm of one scheme. It takes no input and does not activate the app.
/// AppKit windows belong to the main thread, which runs the application's loop (main.swift); the driver's work runs on a
/// thread of its own, so the calls go to the main queue.
private func onMain<T>(_ body: () throws -> T) rethrows -> T {
    if Thread.isMainThread { return try body() }
    return try DispatchQueue.main.sync(execute: body)
}

final class Backdrop {
    private let window: NSWindow

    init(scheme: String) throws {
        guard let gray = Neutral.gray(scheme: scheme) else { throw LabError.usage("--scheme is light or dark") }
        window = try onMain {
            // The first screen is the one with the menu bar, the display CGMainDisplayID names.
            guard let frame = NSScreen.screens.first?.frame else { throw LabError.notRun("no screen for the backdrop") }
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.backgroundColor = NSColor(calibratedWhite: CGFloat(gray), alpha: 1)
            // At the normal level, ordered front: above every other app's window, so none shows through the arm's corners or glass.
            // The arm comes forward above it (Runner's front check), and a window in front of the arm fails the frame (Cover).
            window.level = .normal
            window.isReleasedWhenClosed = false
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.orderFrontRegardless()
            return window
        }
    }

    func close() {
        onMain { window.orderOut(nil) }
    }
}
