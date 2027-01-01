import AppKit
import SwiftUI
import Testing
@testable import Bosun

/// The sidebar is a macOS list that crashes when its rows are built the wrong way (see `ProjectSidebar`).
/// Here the remote indicators come and go in a real, invisible window.
@MainActor
struct SidebarRemoteTests {
    @Test func sidebarSurvivesRemoteIndicatorsComingAndGoing() async throws {
        let list = PreviewData.projectList
        let stores = list.projects.compactMap { list.store(for: $0) }
        // Far off screen and without bringing the app to the front.
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 260, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ProjectSidebar(projects: list).frame(width: 260, height: 420))
        window.orderFrontRegardless()
        defer { window.close() }

        let states: [RemoteState] = [
            .upToDate, .incoming(PreviewData.remoteStatus()), .unreachable(reason: "offline", needsSignIn: false),
            .blocked(paths: ["backlog/X.md"], status: PreviewData.remoteStatus()), .unknown, .incoming(PreviewData.remoteStatus(added: 12)),
            .diverged(.foreignLocalCommits, status: PreviewData.remoteStatus()), .upToDate,
        ]
        for (index, state) in states.enumerated() {
            for (offset, store) in stores.enumerated() {
                store.remoteHost = index.isMultiple(of: 2) ? PreviewData.github : nil
                store.remoteState = offset.isMultiple(of: 2) ? state : .upToDate
                store.lastRemoteCheck = .now
            }
            window.contentView?.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(80))
        }
        #expect(window.contentView != nil)
    }

    /// "Set up backlog" fits completely into the sidebar at its minimum width.
    @Test func setupButtonFitsAtMinimumWidth() {
        let view = NSHostingView(rootView: ProjectSidebar(projects: PreviewData.projectList, onToggle: {}))
        let needed = view.fittingSize.width
        #expect(needed > 150)
        #expect(needed <= ProjectSidebar.minimumWidth)
    }

    /// Image of the real sidebar for review: the Xcode preview of the sidebar crashes on macOS 27.
    /// Runs only with `TEST_RUNNER_BOSUN_SNAPSHOT_DIR=<folder>`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] != nil))
    func snapshotOfSidebarWithRemoteStates() async throws {
        let folder = URL(filePath: ProcessInfo.processInfo.environment["BOSUN_SNAPSHOT_DIR"] ?? "/tmp")
        // Plus a project without a backlog.
        let variants: [(name: String, list: @MainActor () -> ProjectList)] = [
            ("sidebar", { PreviewData.remoteProjectList }), ("sidebar-setup", { PreviewData.unsetProjectList }),
        ]
        for variant in variants {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let list = variant.list()
            let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 280, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            let view = NSHostingView(rootView: ProjectSidebar(projects: list, onToggle: {}).frame(width: 280, height: 360).background(Color.boardBackground))
            window.contentView = view
            window.orderFrontRegardless()
            try await Task.sleep(for: .milliseconds(400))
            view.layoutSubtreeIfNeeded()
            let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(variant.name)-\(appearance.rawValue).png"))
            window.close()
        }
        }
    }
}
