import SwiftUI

/// Toolbar menu: prefix, target, severity, "Only “Plan first”" and "Only ready".
struct FilterMenu: View {
    @Binding var filter: TicketFilter
    /// Choices taken from the project's tickets.
    let prefixes: [String]
    let targets: [String]

    var body: some View {
        Menu {
            if prefixes.count > 1 {
                Section("Prefix") {
                    ForEach(prefixes, id: \.self) { prefix in
                        Toggle(prefix.isEmpty ? String(localized: "No prefix") : prefix, isOn: member(prefix, of: \.prefixes))
                    }
                }
            }
            Section("Severity") {
                ForEach(Severity.allCases, id: \.self) { severity in
                    Toggle(severity.label, isOn: member(severity, of: \.severities))
                }
            }
            if !targets.isEmpty {
                Section("Target") {
                    ForEach(targets, id: \.self) { target in
                        Toggle(target, isOn: member(target, of: \.targets))
                    }
                }
            }
            Divider()
            Toggle("Only “Plan first”", isOn: $filter.onlyPlanFirst)
            Toggle("Only ready", isOn: $filter.onlyReady)
                .help("Not done and not waiting for an open ticket")
            Button("Reset Filters") {
                filter = TicketFilter(text: filter.text)
            }
            .disabled(filter.activeCount == 0)
        } label: {
            // Toolbar button (macOS glass); active filters as a number in the top right.
            Label("Filter", systemImage: filter.activeCount == 0 ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                .labelStyle(.iconOnly)
                .overlay(alignment: .topTrailing) {
                    if filter.activeCount > 0 {
                        Text(filter.activeCount, format: .number)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .background(Color.accentFill, in: Capsule())
                            .offset(x: 8, y: -8)
                    }
                }
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .help(filter.activeCount == 0 ? "Filter by prefix, severity or target" : "\(filter.activeCount) filters active")
    }

    /// One checkmark per value: on means "in the set".
    private func member<Value: Hashable>(_ value: Value, of keyPath: WritableKeyPath<TicketFilter, Set<Value>>) -> Binding<Bool> {
        Binding(
            get: { filter[keyPath: keyPath].contains(value) },
            set: { isOn in
                if isOn { filter[keyPath: keyPath].insert(value) } else { filter[keyPath: keyPath].remove(value) }
            }
        )
    }
}

#Preview("Menu button") {
    @Previewable @State var filter = TicketFilter(severities: [.high])
    FilterMenu(filter: $filter, prefixes: ["APP", "LIB", "VID"], targets: ["shop.acme.com", "acme.com"])
        .padding()
}
