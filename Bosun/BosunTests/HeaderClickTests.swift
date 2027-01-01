import AppKit
import SwiftUI
import Testing
@testable import Bosun

/// Header as a macOS toolbar, checked in the app's real window:
/// the traffic lights are vertically centered, do not jump on collapse, and clicks on toolbar buttons arrive.
@MainActor
struct HeaderClickTests {
    private func boardWindow() throws -> NSWindow {
        try #require(NSApp.windows.first { $0.identifier?.rawValue == BosunApp.boardWindowID })
    }

    /// Center of the close button, measured from the top left.
    private func closeCenter(_ window: NSWindow) -> CGPoint? {
        guard let close = window.standardWindowButton(.closeButton), let frameView = window.contentView?.superview else { return nil }
        let frame = close.convert(close.bounds, to: nil)
        return CGPoint(x: frame.midX, y: frameView.bounds.height - frame.midY)
    }

    /// Finds a button in the toolbar by its tooltip or its accessibility label.
    private func toolbarView(_ text: String, in window: NSWindow) -> NSView? {
        guard let titlebar = window.standardWindowButton(.closeButton)?.superview else { return nil }
        func search(_ view: NSView) -> NSView? {
            if (view.toolTip ?? "").contains(text) || (view.accessibilityLabel() ?? "").contains(text) { return view }
            for sub in view.subviews { if let hit = search(sub) { return hit } }
            return nil
        }
        return search(titlebar)
    }

    private func click(_ view: NSView, in window: NSWindow) async throws {
        let point = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
            window.sendEvent(event)
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test func trafficLightsCenteredAndToolbarClickable() async throws {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: ContentView.sidebarKey)
        defer { defaults.set(previous, forKey: ContentView.sidebarKey) }
        defaults.set(true, forKey: ContentView.sidebarKey)
        try await Task.sleep(for: .milliseconds(800))
        let window = try boardWindow()

        // Centered: the traffic lights sit in the middle of the title bar, not up in the corner.
        let titlebarHeight = try #require(window.standardWindowButton(.closeButton)?.superview?.bounds.height)
        let start = try #require(closeCenter(window))
        #expect(titlebarHeight >= 50, "Title bar is only \(titlebarHeight) pt high")
        #expect(abs(start.y - titlebarHeight / 2) <= 1, "Traffic lights at \(start), title bar \(titlebarHeight)")

        // Click "Hide Sidebar" in the sidebar's toolbar.
        let hide = try #require(toolbarView("Hide Sidebar", in: window), "Button not found in the toolbar")
        try await click(hide, in: window)
        try await Task.sleep(for: .milliseconds(200))
        #expect(defaults.bool(forKey: ContentView.sidebarKey) == false, "Click on \"Hide Sidebar\" did not arrive")

        // No jumping: on collapse the traffic lights stay where they were.
        for _ in 0..<5 {
            window.contentView?.layoutSubtreeIfNeeded()
            #expect(closeCenter(window) == start)
            try await Task.sleep(for: .milliseconds(40))
        }

        // And open again: the button now sits in the toolbar next to the traffic lights.
        let show = try #require(toolbarView("Show Sidebar", in: window), "Button next to the traffic lights not found")
        try await click(show, in: window)
        try await Task.sleep(for: .milliseconds(200))
        #expect(defaults.bool(forKey: ContentView.sidebarKey) == true, "Click on \"Show Sidebar\" did not arrive")
    }
}
