import AppKit
import SwiftUI
import Testing
@testable import Bosun

/// Help page and keyboard shortcuts from a single source.
struct BosunShortcutTests {
    @Test func noShortcutIsUsedTwice() {
        let combos = BosunShortcut.allCases.map { "\($0.modifiers.rawValue)-\(String($0.key.character))" }
        #expect(Set(combos).count == combos.count)
        let titles = BosunShortcut.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
    }

    @Test func labelsLookLikeMacMenus() {
        #expect(BosunShortcut.newTicket.label == "⌘N")
        #expect(BosunShortcut.copyStartPrompt.label == "⇧⌘C")
        #expect(BosunShortcut.openInClaude.label == "⇧⌘↩")
        #expect(BosunShortcut.toggleSidebar.label == "⌃⌘S")
        #expect(BosunShortcut.back.label == "⌘[")
        #expect(BosunShortcut.settings.label == "⌘,")
        #expect(BosunShortcut.help.label == "⌘?")
    }

    /// ⌘B only works in the menu of the menu bar icon. The Help page has to say so.
    @Test func helpSaysWhereTheMenuBarShortcutWorks() {
        #expect(BosunShortcut.showBosun.helpTitle == "Open Bosun (Menu Bar Icon)")
        #expect(BosunShortcut.find.helpTitle == BosunShortcut.find.title)
    }
}

@MainActor
struct HelpNavigationTests {
    @Test func helpIsAPageInTheHistory() {
        let a = Project(path: "/p/a/backlog", lastOpened: .now)
        let list = ProjectList(projects: [a], stores: [:], selectedPath: nil)

        list.select(a)
        list.showHelp()
        #expect(list.showsHelp)
        #expect(!list.showsSettings)
        #expect(list.selected == nil)

        list.showSettings()
        list.goBack()
        #expect(list.showsHelp)
        list.goBack()
        #expect(list.selectedPath == a.path)
        list.goForward()
        #expect(list.showsHelp)
        #expect(list.canGoForward)
    }
}

/// Images for reviewing the help page: light, dark, narrow, and the whole window with its header.
/// Runs only with `TEST_RUNNER_BOSUN_SNAPSHOT_DIR=<folder>`, like `SidebarRemoteTests`.
@MainActor
struct HelpSnapshotTests {
    private var folder: URL { URL(filePath: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] ?? "/tmp") }

    private func snapshot(_ view: some View, size: CGSize, name: String, appearance: NSAppearance.Name, wholeWindow: Bool = false) async throws {
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: size.width, height: size.height),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.sceneBridgingOptions = .all
        window.contentView = host
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(800))
        let target: NSView = wholeWindow ? (host.superview ?? host) : host
        target.layoutSubtreeIfNeeded()
        let rep = try #require(target.bitmapImageRepForCachingDisplay(in: target.bounds))
        target.cacheDisplay(in: target.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name)-\(appearance.rawValue).png"))
        window.close()
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] != nil))
    func snapshotsOfHelp() async throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            try await snapshot(HelpView(projects: PreviewData.discoveredProjectList).background(Color.boardBackground),
                               size: CGSize(width: 640, height: 1500), name: "help", appearance: appearance)
            try await snapshot(SettingsView(projects: PreviewData.discoveredProjectList).background(Color.boardBackground),
                               size: CGSize(width: 640, height: 1300), name: "settings", appearance: appearance)
        }
        try await snapshot(HelpView(projects: PreviewData.projectList).background(Color.boardBackground),
                           size: CGSize(width: 420, height: 1700), name: "help-narrow", appearance: .aqua)

        for (width, name) in [(1400.0, "board-wide"), (900.0, "board-narrow")] {
            let projects = PreviewData.projectList
            try await snapshot(ContentView(projects: projects), size: CGSize(width: width, height: 500),
                               name: name, appearance: .aqua, wholeWindow: true)
        }
        let start = PreviewData.projectList
        start.showStart()
        try await snapshot(ContentView(projects: start), size: CGSize(width: 1100, height: 400),
                           name: "start-toolbar", appearance: .darkAqua, wholeWindow: true)
    }
}

/// Settings and help: the scroll bar sits at the window edge, not next to the 640 pt wide content.
@MainActor
struct ReadableWidthTests {
    static func scrollViews(in view: NSView) -> [NSScrollView] {
        let own: [NSScrollView] = (view as? NSScrollView).map { [$0] } ?? []
        return own + view.subviews.flatMap { scrollViews(in: $0) }
    }

    @Test(arguments: ["settings", "help"])
    func scrollAreaSpansTheWholePage(page: String) async throws {
        let projects = PreviewData.discoveredProjectList
        if page == "settings" { projects.showSettings() } else { projects.showHelp() }
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 1400, height: 700),
                              styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: ContentView(projects: projects).frame(width: 1400, height: 700))
        host.sceneBridgingOptions = .all
        window.contentView = host
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(800))
        host.layoutSubtreeIfNeeded()

        let widest = try #require(Self.scrollViews(in: host).max { $0.frame.width < $1.frame.width })
        // The sidebar takes its share on the left, the rest belongs to the scroll view: much wider than 640.
        #expect(widest.frame.width > 900, "Scroll view is only \(widest.frame.width) pt wide")

        if let folder = ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] {
            // Always show scroll bars, like "Show scroll bars: Always" in System Settings.
            widest.scrollerStyle = .legacy
            widest.hasVerticalScroller = true
            try await Task.sleep(for: .milliseconds(300))
            let frame = host.superview ?? host
            let rep = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
            frame.cacheDisplay(in: frame.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: folder).appending(path: "scroll-\(page).png"))
        }
        window.close()
    }
}
