import SwiftUI

/// Shows the ticket body with simple Markdown rendering: headings, checkboxes,
/// lists and inline styling. Tables and code blocks appear as text.
struct MarkdownBodyView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Self.blocks(from: markdown).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .lineSpacing(3)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    enum Block: Equatable {
        case heading(level: Int, text: String)
        case checkbox(isChecked: Bool, text: String)
        case bullet(text: String)
        case paragraph(text: String)
        case spacer
    }

    /// Splits the text into blocks. As in Markdown, consecutive text lines form one paragraph,
    /// a new one starts only after a blank line. Indented continuation lines belong to the item above.
    /// Code blocks, table rows and numbered items stay line by line.
    static func blocks(from markdown: String) -> [Block] {
        var blocks: [Block] = []
        var inCodeFence = false
        for rawLine in markdown.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                inCodeFence.toggle()
                blocks.append(.paragraph(text: rawLine))
                continue
            }
            if inCodeFence {
                blocks.append(.paragraph(text: rawLine))
                continue
            }
            if line.isEmpty {
                blocks.append(.spacer)
                continue
            }
            if let match = line.firstMatch(of: /^(#{1,6})\s+(.*)$/) {
                blocks.append(.heading(level: match.1.count, text: String(match.2)))
            } else if let match = line.firstMatch(of: /^[-*]\s+\[([ xX])\]\s+(.*)$/) {
                blocks.append(.checkbox(isChecked: match.1 != " ", text: String(match.2)))
            } else if let match = line.firstMatch(of: /^[-*]\s+(.*)$/) {
                blocks.append(.bullet(text: String(match.1)))
            } else if let last = blocks.last,
                      // Trimmed at the front, not at the back: two spaces at the end are a deliberate line break.
                      let joined = joining(String(rawLine.drop { $0.isWhitespace }), to: last, indented: rawLine.first?.isWhitespace == true) {
                blocks[blocks.count - 1] = joined
            } else {
                blocks.append(.paragraph(text: rawLine))
            }
        }
        return blocks
    }

    /// Appends a continuation line to the block before it if it belongs there. Otherwise `nil`.
    private static func joining(_ line: String, to block: Block, indented: Bool) -> Block? {
        // Table rows and numbered items always stand on their own.
        if line.hasPrefix("|") || line.firstMatch(of: /^\d+[.)]\s/) != nil { return nil }
        func join(_ text: String) -> String {
            // Two spaces or a backslash at the end of the line: deliberate line break.
            if text.hasSuffix("  ") { return text.trimmingCharacters(in: .whitespaces) + "\n" + line }
            if text.hasSuffix("\\") { return String(text.dropLast()) + "\n" + line }
            return text + " " + line
        }
        switch block {
        case .paragraph(let text):
            let previous = text.trimmingCharacters(in: .whitespaces)
            if previous.hasPrefix("|") || previous.hasPrefix("```") { return nil }
            return .paragraph(text: join(text))
        case .bullet(let text) where indented:
            return .bullet(text: join(text))
        case .checkbox(let isChecked, let text) where indented:
            return .checkbox(isChecked: isChecked, text: join(text))
        default:
            return nil
        }
    }

    @ViewBuilder
    private func view(for block: Block) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(inline(text))
                .font(level <= 2 ? .headline : .subheadline.weight(.semibold))
                .padding(.top, 12)
        case .checkbox(let isChecked, let text):
            Label {
                Text(inline(text))
            } icon: {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isChecked ? Color.brand : .secondary)
            }
        case .bullet(let text):
            Label {
                Text(inline(text))
            } icon: {
                Text("•").foregroundStyle(.secondary)
            }
        case .paragraph(let text):
            Text(inline(text))
        case .spacer:
            Color.clear.frame(height: 2)
        }
    }

    /// Bold, italic, `code` and links within a line.
    private func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

#Preview("Ticket body") {
    ScrollView {
        MarkdownBodyView(markdown: PreviewData.sampleBody + "\n\n## Plan\n_(empty)_\n\n### Subsection\nText with a [link](https://example.com).")
            .font(.callout)
            .padding()
    }
    .frame(width: 360, height: 500)
}

#Preview("Wrapped paragraph") {
    ScrollView {
        MarkdownBodyView(markdown: """
        ## Problem
        `/news` on acme.org lists all posts without a filter (live HTML from 20.10.2026). The
        redesign prototype `sites/acme-org/prototype/news.html` has a filter bar “Filter by
        topic”: All, Product, Company and more, each with its own
        color.

        ## Acceptance Criteria
        - [ ] `/news`: filter bar with the topics from the prototype, on desktop, laptop,
              tablet and phone (screenshot per breakpoint)
        - [ ] Each filter shows only posts of its topic, “All” shows all (one test per
              filter in the preview)
        """)
        .font(.callout)
        .padding(28)
    }
    .frame(width: 540, height: 420)
}

