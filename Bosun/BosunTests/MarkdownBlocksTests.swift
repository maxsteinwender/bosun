import Testing
@testable import Bosun

/// Wrapped lines form one paragraph, as in Markdown.
@MainActor
struct MarkdownBlocksTests {
    /// Excerpt from acme-website MKT-03, wrapped as in the file.
    private let mli03 = """
    ## Problem
    `/news` auf acme.org listet alle Beiträge ohne Filter (Live-HTML vom 20.10.2026). Der
    Redesign-Prototyp `sites/acme-org/prototyp/news.html` hat eine Filterleiste „Nach
    Thema filtern“: Alle, Produkt, Unternehmen und weitere, jede mit eigener
    Farbe.

    In Framer braucht das ein Feld.

    ## Akzeptanzkriterien
    - [ ] `/news`: Filterleiste mit den Themen aus dem Prototyp, auf Desktop, Laptop,
          Tablet und Phone (Screenshot je Breakpoint)
    - [x] Jeder Filter zeigt nur Beiträge seines Themas
    - Neues Layout der News-Seite
      über den Filter hinaus
    """

    @Test func wrappedLinesBecomeOneParagraph() {
        let blocks = MarkdownBodyView.blocks(from: mli03)
        #expect(blocks[0] == .heading(level: 2, text: "Problem"))
        #expect(blocks[1] == .paragraph(text: "`/news` auf acme.org listet alle Beiträge ohne Filter (Live-HTML vom 20.10.2026). Der Redesign-Prototyp `sites/acme-org/prototyp/news.html` hat eine Filterleiste „Nach Thema filtern“: Alle, Produkt, Unternehmen und weitere, jede mit eigener Farbe."))
        #expect(blocks[2] == .spacer)
        #expect(blocks[3] == .paragraph(text: "In Framer braucht das ein Feld."))
    }

    @Test func indentedLinesBelongToTheirPoint() {
        let blocks = MarkdownBodyView.blocks(from: mli03)
        #expect(blocks.contains(.checkbox(isChecked: false, text: "`/news`: Filterleiste mit den Themen aus dem Prototyp, auf Desktop, Laptop, Tablet und Phone (Screenshot je Breakpoint)")))
        #expect(blocks.contains(.checkbox(isChecked: true, text: "Jeder Filter zeigt nur Beiträge seines Themas")))
        #expect(blocks.contains(.bullet(text: "Neues Layout der News-Seite über den Filter hinaus")))
        #expect(blocks.count == 9)
    }

    @Test func newPointsHeadingsAndUnindentedLinesStartNewBlocks() {
        let blocks = MarkdownBodyView.blocks(from: "- eins\n- zwei\nText danach\n# Titel\nAbsatz")
        #expect(blocks == [.bullet(text: "eins"), .bullet(text: "zwei"), .paragraph(text: "Text danach"),
                           .heading(level: 1, text: "Titel"), .paragraph(text: "Absatz")])
    }

    @Test func codeTablesNumbersAndHardBreaksKeepTheirLines() {
        let blocks = MarkdownBodyView.blocks(from: "```\nlet a = 1\nlet b = 2\n```\n| A | B |\n| 1 | 2 |\n1. erstens\n2. zweitens\n\nZeile eins  \nZeile zwei")
        #expect(blocks == [
            .paragraph(text: "```"), .paragraph(text: "let a = 1"), .paragraph(text: "let b = 2"), .paragraph(text: "```"),
            .paragraph(text: "| A | B |"), .paragraph(text: "| 1 | 2 |"),
            .paragraph(text: "1. erstens"), .paragraph(text: "2. zweitens"), .spacer,
            .paragraph(text: "Zeile eins\nZeile zwei"),
        ])
    }
}
