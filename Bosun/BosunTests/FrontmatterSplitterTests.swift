import Testing
@testable import Bosun

struct FrontmatterSplitterTests {
    @Test func splitsFrontmatterAndBody() throws {
        let parts = try #require(FrontmatterSplitter.split("---\nid: A-1\n---\n\n## Problem\nText"))
        #expect(parts.frontmatter == "id: A-1")
        #expect(parts.body == "## Problem\nText")
    }

    @Test func handlesWindowsLineEndings() throws {
        let parts = try #require(FrontmatterSplitter.split("---\r\nid: A-1\r\n---\r\nBody"))
        #expect(parts.frontmatter == "id: A-1")
        #expect(parts.body == "Body")
    }

    @Test func ignoresByteOrderMark() throws {
        let parts = try #require(FrontmatterSplitter.split("\u{FEFF}---\nid: A-1\n---\n"))
        #expect(parts.frontmatter == "id: A-1")
    }

    @Test func returnsNilWithoutOpeningFence() {
        #expect(FrontmatterSplitter.split("# Backlog\n---\nid: A-1\n---") == nil)
    }

    @Test func returnsNilWithoutClosingFence() {
        #expect(FrontmatterSplitter.split("---\nid: A-1\ntitle: offen") == nil)
    }
}
