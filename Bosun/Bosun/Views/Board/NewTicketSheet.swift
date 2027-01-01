import SwiftUI

/// "New Ticket" dialog. Bosun assigns number and file name, the file follows the repo's README.
struct NewTicketSheet: View {
    let store: BoardStore
    @State var draft: NewTicketDraft
    var onDone: () -> Void = {}

    @State private var isCreating = false
    /// Why the last attempt to create failed (e.g. the file already existed).
    @State private var failure: String?
    /// Whether the user changed the slug. Otherwise it follows the title.
    @State private var slugEdited = false
    @State private var newPrefix = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("New Ticket")
                    .font(.system(size: 22, weight: .bold))
                Spacer()
                CloseButton(action: onDone)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 4)

            Form {
                Section {
                    prefixField
                    TextField("Title", text: $draft.title, prompt: Text("In short: what is missing or in the way"))
                        .focused($titleFocused)
                        .onChange(of: draft.title) { _, title in
                            if !slugEdited { draft.slug = NewTicketDraft.slug(from: title) }
                        }
                    TextField("Slug", text: Binding(
                        get: { draft.slug },
                        set: { draft.slug = $0; slugEdited = true }
                    ), prompt: Text("short-and-clear"))
                    .help("Part of the file name. Slugs are usually in English.")
                }

                Section {
                    Picker("Status", selection: $draft.status) {
                        ForEach(store.newTicketColumns) { column in
                            Text(column.title).tag(column.id)
                        }
                    }
                    // Only fields that the repo template has. Without a template it is all of them.
                    if template.has("severity") {
                        Picker("Severity", selection: $draft.severity) {
                            ForEach(Severity.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                    }
                    if template.has("mode") {
                        Picker("Mode", selection: $draft.mode) {
                            Text("Plan first").tag("plan-first")
                            Text("Direct").tag("direct")
                        }
                        .pickerStyle(.segmented)
                    }
                    ForEach(template.otherFieldNames, id: \.self) { field in
                        otherField(field)
                    }
                    if template.has("target") { targetField }
                    if template.has("source") { TextField("Source", text: $draft.source) }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            footer
        }
        .onAppear { titleFocused = true }
    }

    @ViewBuilder
    private var prefixField: some View {
        if draft.unprefixed {
            // Repos without a prefix: only show the next number, nothing to choose.
            LabeledContent("ID") {
                Text(store.expectedID(for: ""))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .help("Repo without prefixes: Bosun assigns the next number")
        } else if newPrefix || store.knownPrefixes.isEmpty {
            TextField("Prefix", text: Binding(
                get: { draft.prefix },
                set: { draft.prefix = $0.uppercased() }
            ), prompt: Text("e.g. APP"))
        } else {
            Picker("Prefix", selection: Binding(
                get: { draft.prefix },
                set: { value in
                    if value == "__new" { newPrefix = true; draft.prefix = "" } else { draft.prefix = value }
                }
            )) {
                ForEach(store.knownPrefixes, id: \.self) { Text($0).tag($0) }
                Divider()
                Text("New Prefix…").tag("__new")
            }
        }
    }

    private var template: TicketTemplate { store.ticketTemplate }

    /// A field from the template that Bosun does not know (e.g. `owner`): text plus a picker of the values in the repo.
    private func otherField(_ field: String) -> some View {
        let values = store.knownValues(forField: field)
        return HStack {
            TextField(field.prefix(1).uppercased() + field.dropFirst(), text: Binding(
                get: { draft.otherFields[field] ?? "" },
                set: { draft.otherFields[field] = $0 }
            ), prompt: Text(template.listFieldNames.contains(field) ? "e.g. workspace, deck" : "optional"))
            if !values.isEmpty {
                Menu {
                    ForEach(values, id: \.self) { value in
                        Button(value) { draft.otherFields[field] = value }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .fixedSize()
                .help("Existing values")
            }
        }
    }

    private var targetField: some View {
        HStack {
            TextField("Target", text: $draft.target, prompt: Text("optional"))
            if !store.knownTargets.isEmpty {
                Menu {
                    ForEach(store.knownTargets, id: \.self) { target in
                        Button(target) { draft.target = target }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .fixedSize()
                .help("Existing targets")
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let failure {
                    Text(failure)
                        .foregroundStyle(Color.redText)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let problem = draft.problems.first, !draft.title.isEmpty || newPrefix {
                    Text(problem)
                        .foregroundStyle(Color.redText)
                } else if draft.problems.isEmpty {
                    Text(draft.fileName(id: store.expectedID(for: draft.prefix)))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help("Name of the new file")
                }
            }
            .font(.caption)
            Spacer()
            // The close button at the top handles Esc.
            Button("Cancel", role: .cancel) { onDone() }
            Button {
                isCreating = true
                failure = nil
                Task {
                    let created = await store.createTicket(draft)
                    isCreating = false
                    if created { onDone() } else { failure = store.notice?.text }
                }
            } label: {
                if isCreating { ProgressView().controlSize(.small) } else { Text("Create") }
            }
            .keyboardShortcut(.defaultAction)
            // Default button with white text: the stronger blue, in dark mode too.
            .tint(.accentFill)
            .disabled(!draft.problems.isEmpty || isCreating)
        }
        .padding()
    }
}

#Preview("Empty, in the card") {
    DetailCard {
        NewTicketSheet(store: PreviewData.store, draft: PreviewData.store.newTicketDraft(status: "open"))
    }
    .padding(20)
    .frame(width: 520, height: 640)
    .background(Color.boardBackground)
}

#Preview("Filled in") {
    var draft = PreviewData.store.newTicketDraft(status: "blocked")
    draft.title = "Checkout: add FAQ question about returns"
    draft.slug = "faq-returns"
    draft.severity = .high
    return NewTicketSheet(store: PreviewData.store, draft: draft)
        .frame(width: 600, height: 560)
}

#Preview("No prefix (numbered backlog)") {
    var draft = PreviewData.numberedStore.newTicketDraft(status: nil)
    draft.title = "Swap the avatar on all platforms"
    draft.slug = "avatar-swap"
    return NewTicketSheet(store: PreviewData.numberedStore, draft: draft)
        .frame(width: 600, height: 560)
}

#Preview("New prefix, invalid") {
    var draft = PreviewData.store.newTicketDraft(status: nil)
    draft.prefix = "x1"
    draft.title = "Something"
    return NewTicketSheet(store: PreviewData.store, draft: draft)
        .frame(width: 600, height: 560)
}
