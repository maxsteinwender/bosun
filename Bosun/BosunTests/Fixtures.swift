import Foundation
@testable import Bosun

/// Access to the test files under `BosunTests/Fixtures/`. They are written in German on purpose: repos can use any language.
enum Fixtures {
    static let backlogURL = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "Fixtures/backlog")

    static let dummyFingerprint = FileFingerprint(modificationDate: .distantPast, size: 0, sha256: "")

    /// Reads a fixture file and parses it.
    static func parse(_ relativePath: String) throws -> TicketParser.Outcome {
        let url = backlogURL.appending(path: relativePath)
        let text = try String(contentsOf: url, encoding: .utf8)
        return TicketParser.parse(
            text: text,
            fileURL: url,
            isInDoneFolder: relativePath.hasPrefix("done/"),
            fingerprint: dummyFingerprint
        )
    }

    /// Parses text directly, for made-up edge cases.
    static func parse(text: String, fileName: String = "LIB-03-test.md") -> TicketParser.Outcome {
        TicketParser.parse(
            text: text,
            fileURL: URL(filePath: "/tmp/backlog/\(fileName)"),
            isInDoneFolder: false,
            fingerprint: dummyFingerprint
        )
    }
}

extension TicketParser.Outcome {
    /// The ticket, or `nil` if a LoadIssue came out.
    var ticket: Ticket? {
        if case .ticket(let ticket) = self { return ticket }
        return nil
    }

    var issue: LoadIssue? {
        if case .issue(let issue) = self { return issue }
        return nil
    }
}
