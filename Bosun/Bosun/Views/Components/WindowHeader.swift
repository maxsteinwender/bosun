import SwiftUI

/// What the header needs to know about the window: the projects (back/forward, title pill) and the sidebar.
struct HeaderContext {
    let projects: ProjectList
    var showsSidebar = true
    var toggleSidebar: () -> Void = {}
}

extension EnvironmentValues {
    @Entry var headerContext: HeaderContext?
}

/// The header of every view as a real macOS toolbar: back/forward and the title pill on the left,
/// the view's elements on the right. Glass, size and spacing come from macOS, so the traffic lights sit centered.
private struct WindowToolbar<Trailing: ToolbarContent>: ViewModifier {
    let trailing: Trailing
    /// Help button on the far right. The board places it itself between filter and plus and turns it off here.
    var showsHelpButton = true
    @Environment(\.headerContext) private var context

    func body(content: Content) -> some View {
        content.toolbar {
            // When the sidebar is closed, its button sits here next to the traffic lights (otherwise it is in the
            // sidebar).
            if let context, !context.showsSidebar {
                ToolbarItem(placement: .navigation) {
                    Button("Show Sidebar", systemImage: "sidebar.left", action: context.toggleSidebar)
                        .help("Show sidebar (\(BosunShortcut.toggleSidebar.label))")
                }
                ToolbarSpacer(.fixed, placement: .navigation)
            }
            if let projects = context?.projects {
                ToolbarItemGroup(placement: .navigation) {
                    Button("Back", systemImage: "chevron.left") { projects.goBack() }
                        .disabled(!projects.canGoBack)
                        .help("Back (\(BosunShortcut.back.label))")
                    Button("Forward", systemImage: "chevron.right") { projects.goForward() }
                        .disabled(!projects.canGoForward)
                        .help("Forward (\(BosunShortcut.forward.label))")
                }
                // macOS merges everything on the left into one capsule, even with a spacer in between.
                ToolbarItem(placement: .navigation) {
                    TitlePill(projects: projects)
                }
            }
            trailing
            if showsHelpButton, let projects = context?.projects, !projects.showsHelp {
                ToolbarSpacer(.flexible, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) {
                    HelpButton(projects: projects)
                }
            }
        }
    }
}

/// Opens the "Help" page.
struct HelpButton: View {
    let projects: ProjectList

    var body: some View {
        Button("Help", systemImage: "info.circle") { projects.showHelp() }
            .help("Help: shortcuts, projects, sync (\(BosunShortcut.help.label))")
    }
}

extension View {
    /// Header with elements on the right, e.g. search and buttons of the board.
    /// `showsHelpButton: false` when the view places the help button itself (board).
    func windowToolbar(showsHelpButton: Bool = true, @ToolbarContentBuilder trailing: () -> some ToolbarContent) -> some View {
        modifier(WindowToolbar(trailing: trailing(), showsHelpButton: showsHelpButton))
    }

    /// Header with only back/forward, title pill and help button.
    func windowToolbar() -> some View {
        modifier(WindowToolbar(trailing: ToolbarItemGroup(placement: .primaryAction) {}))
    }
}

enum WindowHeaderMetrics {
    /// Height of the round glass buttons outside the toolbar (e.g. Settings at the bottom of the sidebar).
    static let controlHeight: CGFloat = 34
}

/// Round glass button for the header, all the same size.
/// `prominent` tints it in the accent color, e.g. "New Ticket".
struct HeaderIconButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        HeaderIcon(label: configuration.label, prominent: prominent, isPressed: configuration.isPressed)
    }
}

/// Content of a round header button, also used as a menu label (filter).
struct HeaderIcon<Label: View>: View {
    let label: Label
    var prominent = false
    var isPressed = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .labelStyle(.iconOnly)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(prominent ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .frame(width: WindowHeaderMetrics.controlHeight, height: WindowHeaderMetrics.controlHeight)
            .contentShape(Circle())
            .glassEffect(prominent ? .regular.tint(.accentFill).interactive() : .regular.interactive(), in: Circle())
            .opacity(isEnabled ? (isPressed ? 0.75 : 1) : 0.4)
    }
}

/// Custom search field in the toolbar, always open, left of "Reload". ⌘F focuses it, Esc clears it.
/// The toolbar draws the glass around it.
struct HeaderSearchField: View {
    @Binding var text: String
    var prompt = String(localized: "Search")
    /// Counted up on ⌘F; every change focuses the field.
    var focusRequest = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onExitCommand { text = ""; isFocused = false }
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        // Gives way in a narrow window instead of pushing out the title pill and buttons.
        .frame(minWidth: 180, idealWidth: 280, maxWidth: 280)
        .onChange(of: focusRequest) { isFocused = true }
    }
}

#Preview("Toolbar with search") {
    @Previewable @State var text = ""
    NavigationSplitView {
        List { Label("Home", systemImage: "house") }
    } detail: {
        Color.boardBackground
            .windowToolbar {
                ToolbarItem(placement: .primaryAction) {
                    HeaderSearchField(text: $text, prompt: "ID, title, severity, target")
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Reload", systemImage: "arrow.clockwise") {}
                    Button("Filter", systemImage: "line.3.horizontal.decrease") {}
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) {
                    Button("New Ticket", systemImage: "plus") {}
                        .buttonStyle(.glassProminent)
                }
            }
    }
    .toolbar(removing: .title)
    .environment(\.headerContext, HeaderContext(projects: PreviewData.projectList))
    .tint(.brand)
    .frame(width: 1200, height: 200)
}

#Preview("Toolbar without buttons, dark") {
    NavigationSplitView {
        List { Label("Home", systemImage: "house") }
    } detail: {
        Color.boardBackground.windowToolbar()
    }
    .toolbar(removing: .title)
    .environment(\.headerContext, HeaderContext(projects: PreviewData.projectList))
    .tint(.brand)
    .frame(width: 1000, height: 200)
    .preferredColorScheme(.dark)
}
