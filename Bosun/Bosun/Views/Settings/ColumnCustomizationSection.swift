import SwiftUI

/// Settings › Customize Columns: rename and show or hide columns per project.
/// Applies only in Bosun, the repo stays unchanged.
struct ColumnCustomizationSection: View {
    let projects: ProjectList
    @State private var projectPath: String?

    var body: some View {
        Section {
            if projects.projects.isEmpty {
                Text("No projects yet.")
                    .foregroundStyle(.secondary)
            } else {
                Picker("Project", selection: Binding(
                    get: { selectedProject?.path ?? "" },
                    set: { projectPath = $0 }
                )) {
                    ForEach(projects.recentProjects) { project in
                        Text(project.name).tag(project.path)
                    }
                }
                if let project = selectedProject, let store = projects.store(for: project) {
                    ForEach(columns(of: store)) { column in
                        ColumnRow(column: column, store: store)
                    }
                    Button("Reset to the names from the repo") {
                        store.columnCustomization = ColumnCustomization()
                    }
                    .disabled(store.columnCustomization.isEmpty)
                } else {
                    Text("The project is still loading.")
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Customize Columns")
        } footer: {
            Text("Only applies to Bosun on this Mac. The status values in the ticket files and board.yml stay the same.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// Selected first: the most recently opened project.
    private var selectedProject: Project? {
        projects.projects.first { $0.path == projectPath } ?? projects.recentProjects.first
    }

    /// Columns from the repo (without renaming) plus the trash, if there is one.
    private func columns(of store: BoardStore) -> [BoardSchema.Column] {
        store.baseSchema.columns + (store.baseSchema.trashFolder == nil ? [] : [BoardSchema.trashColumn])
    }

    /// One column: icon, name to override (empty = name from the repo), eye to show or hide.
    private struct ColumnRow: View {
        let column: BoardSchema.Column
        let store: BoardStore

        var body: some View {
            let isHidden = store.columnCustomization.hidden.contains(column.id)
            HStack(spacing: 10) {
                Image(systemName: column.symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                TextField(column.title, text: Binding(
                    get: { store.columnCustomization.titles[column.id] ?? "" },
                    set: { store.columnCustomization.rename(column.id, to: $0, original: column.title) }
                ), prompt: Text(column.title))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .opacity(isHidden ? 0.5 : 1)
                // Fixed width so that all text fields have the same length.
                Text(column.id == BoardSchema.trashColumn.id ? "trash/" : column.id)
                    .font(.caption.monospaced())
                    .foregroundStyle(.tertiary)
                    .frame(width: 92, alignment: .trailing)
                    .help(column.id == BoardSchema.trashColumn.id ? "Folder for sorted-out tickets" : "Status value in the files, always stays the same")
                Button(isHidden ? "Show" : "Hide", systemImage: isHidden ? "eye.slash" : "eye") {
                    store.columnCustomization.setHidden(column.id, !isHidden)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(isHidden ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.brand))
                .help(isHidden ? "Show \(column.title)" : "Hide \(column.title)")
            }
        }
    }
}

#Preview("With projects") {
    let projects = PreviewData.projectList
    if let project = projects.recentProjects.first, let store = projects.store(for: project) {
        store.columnCustomization = ColumnCustomization(titles: ["review": "To check"], hidden: ["parked"])
    }
    return Form { ColumnCustomizationSection(projects: projects) }
        .formStyle(.grouped)
        .frame(width: 640, height: 520)
}

#Preview("No projects") {
    Form { ColumnCustomizationSection(projects: ProjectList(projects: [], stores: [:], selectedPath: nil)) }
        .formStyle(.grouped)
        .frame(width: 640, height: 200)
}
