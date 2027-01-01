import Foundation

/// Splits the ticket text for the tabs in the detail view: Description and Plan.
/// "Plan" and "Result" go into the Plan tab, everything else into the description.
nonisolated enum TicketSections {
    struct Split: Equatable, Sendable {
        var description: String
        /// The "Plan" and "Result" sections with their headings, or `nil` if there is nothing real in them.
        var plan: String?
    }

    static let planHeadings: Set<String> = ["plan", "result"]

    static func split(_ body: String) -> Split {
        var description: [String] = []
        var plan: [String] = []
        var inPlan = false
        for line in body.components(separatedBy: "\n") {
            if line.hasPrefix("## ") {
                let heading = line.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased()
                inPlan = planHeadings.contains(heading)
            }
            if inPlan { plan.append(line) } else { description.append(line) }
        }
        let planText = plan.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return Split(
            description: description.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
            plan: hasContent(planText) ? planText : nil
        )
    }

    /// Is there more under the headings than placeholders like `_(empty)_`?
    private static func hasContent(_ text: String) -> Bool {
        text.components(separatedBy: "\n").contains { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            return !trimmed.isEmpty && !trimmed.hasPrefix("## ") && !(trimmed.hasPrefix("_(") && trimmed.hasSuffix(")_"))
        }
    }
}
