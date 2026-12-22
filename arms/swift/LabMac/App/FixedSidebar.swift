// Adapted from OpenBoard, mac/Sources/OpenBoard/AppKit/FixedSidebar.swift (MIT, Copyright (c) 2026 igorsyrbu and
// OpenBoard contributors; the licence is in arms/swift/NOTICE).
import AppKit
import SwiftUI

/// Keeps the sidebar of the `NavigationSplitView` it sits in from folding away when its divider is dragged in. SwiftUI
/// leaves the AppKit split view item collapsible and turns that back on as it updates, so this watches the item and
/// turns it off again each time.
struct FixedSidebar: NSViewRepresentable {
    final class Probe: NSView {
        private var collapsing: NSKeyValueObservation?
        private var sidebar: NSSplitViewItem?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The split view is built in the same pass; look for it once it is in the window.
            Task { @MainActor [weak self] in self?.holdSidebar() }
        }

        private func holdSidebar() {
            guard collapsing == nil,
                let split = window?.contentView.flatMap(Self.splitView(in:)),
                let sidebar = (split.delegate as? NSSplitViewController)?.splitViewItems.first
            else { return }
            self.sidebar = sidebar
            collapsing = sidebar.observe(\.canCollapse) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.hold() }
            }
            hold()
        }

        private func hold() {
            if sidebar?.canCollapse == true { sidebar?.canCollapse = false }
        }

        private static func splitView(in view: NSView) -> NSSplitView? {
            if let split = view as? NSSplitView { return split }
            return view.subviews.lazy.compactMap(splitView(in:)).first
        }
    }

    func makeNSView(context: Context) -> NSView {
        Probe()
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
