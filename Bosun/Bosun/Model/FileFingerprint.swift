import CryptoKit
import Foundation

/// Remembers what a file looked like when it was loaded. Bosun uses this to check before
/// writing whether someone (e.g. Claude Code) has changed the file in the meantime.
nonisolated struct FileFingerprint: Hashable, Sendable {
    let modificationDate: Date
    let size: Int
    let sha256: String

    init(modificationDate: Date, size: Int, sha256: String) {
        self.modificationDate = modificationDate
        self.size = size
        self.sha256 = sha256
    }

    /// Computes the fingerprint from the file contents and the modification date.
    init(data: Data, modificationDate: Date) {
        let digest = SHA256.hash(data: data)
        self.init(
            modificationDate: modificationDate,
            size: data.count,
            sha256: digest.map { String(format: "%02x", $0) }.joined()
        )
    }
}
