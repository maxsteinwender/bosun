import Foundation
import Testing
import Yams
@testable import Bosun

struct FrontmatterEditorTests {
    let ticket = """
        ---
        id: APP-44
        title: Kasse – FAQ
        status: blocked
        severity: niedrig
        blocked_by: []
        ---

        ## Problem
        status: blocked steht auch im Body und bleibt.

        """

    @Test func replacesOnlyTheStatusLine() throws {
        let result = try FrontmatterEditor.setField("status", to: "open", in: ticket)
        #expect(result == ticket.replacingOccurrences(of: "status: blocked\nseverity", with: "status: open\nseverity"))
    }

    @Test func bodyStaysByteIdentical() throws {
        let result = try FrontmatterEditor.setField("severity", to: "hoch", in: ticket)
        let before = try #require(FrontmatterSplitter.split(ticket))
        let after = try #require(FrontmatterSplitter.split(result))
        #expect(after.body == before.body)
        #expect(result.hasSuffix("status: blocked steht auch im Body und bleibt.\n"))
    }

    @Test func keepsWindowsLineEndings() throws {
        let crlf = "---\r\nid: X-1\r\nstatus: review\r\n---\r\nBody\r\n"
        let result = try FrontmatterEditor.setField("status", to: "done", in: crlf)
        #expect(result == "---\r\nid: X-1\r\nstatus: done\r\n---\r\nBody\r\n")
    }

    @Test func insertsMissingFieldBeforeClosingFence() throws {
        let result = try FrontmatterEditor.setField("severity", to: "hoch", in: "---\nid: X-1\n---\nBody")
        #expect(result == "---\nid: X-1\nseverity: hoch\n---\nBody")
    }

    @Test func ignoresIndentedKeysAndSimilarNames() throws {
        let text = "---\nid: X-1\nstatus_note: x\nlist:\n  status: nested\nstatus: open\n---\n"
        let result = try FrontmatterEditor.setField("status", to: "review", in: text)
        #expect(result == "---\nid: X-1\nstatus_note: x\nlist:\n  status: nested\nstatus: review\n---\n")
    }

    @Test func throwsWithoutFrontmatter() {
        #expect(throws: FrontmatterEditor.EditError.noFrontmatter) {
            try FrontmatterEditor.setField("status", to: "open", in: "# Kein Frontmatter")
        }
    }

    @Test(arguments: [
        ("open", "open"),
        ("in-progress", "in-progress"),
        ("Footer: Icons", "\"Footer: Icons\""),
        ("# Hash", "\"# Hash\""),
        ("yes", "\"yes\""),
        ("2026", "\"2026\""),
        ("", "\"\""),
        ("Sag \"Hallo\"", "Sag \"Hallo\""),
        ("- Liste", "\"- Liste\""),
    ])
    func quotesOnlyWhenNeeded(input: String, expected: String) {
        #expect(FrontmatterEditor.quoteIfNeeded(input) == expected)
    }

    @Test(arguments: ["Footer: Icons; FAQ", "# nicht Kommentar", "yes", "2026", "Text mit \"Zitat\": drin", "ende:"])
    func quotedValuesRoundTripThroughYAML(value: String) throws {
        let text = try FrontmatterEditor.setField("title", to: value, in: "---\nid: X-1\n---\n")
        let parts = try #require(FrontmatterSplitter.split(text))
        let decoded = try YAMLDecoder().decode([String: String].self, from: parts.frontmatter)
        #expect(decoded["title"] == value)
    }
}
