import Foundation

/// Fixed details about the app and its author, for the About window and the Help menu.
nonisolated enum AppInfo {
    static let author = "Max Steinwender"
    static let copyright = "© 2026 Max Steinwender"
    static let websiteURL = URL(string: "https://maxsteinwender.com")!
    static let repositoryURL = URL(string: "https://github.com/maxsteinwender/bosun")!

    /// Opens the form for a bug on GitHub with the versions filled in. Nothing is sent until the person submits it there.
    static var reportProblemURL: URL {
        issueFormURL(template: "bug.yml", fields: ["version": systemSummary])
    }

    static let suggestIdeaURL = issueFormURL(template: "idea.yml")

    /// `fields` are the ids from the form in `.github/ISSUE_TEMPLATE/`.
    private static func issueFormURL(template: String, fields: [String: String] = [:]) -> URL {
        let values = ["template": template].merging(fields) { first, _ in first }
        return repositoryURL.appending(path: "issues/new")
            .appending(queryItems: values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) })
    }

    /// E.g. "Bosun 1.4 (6), macOS 26.2, Apple silicon".
    static var systemSummary: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let patch = system.patchVersion > 0 ? ".\(system.patchVersion)" : ""
        #if arch(arm64)
        let chip = "Apple silicon"
        #else
        let chip = "Intel"
        #endif
        return "Bosun \(version) (\(build)), macOS \(system.majorVersion).\(system.minorVersion)\(patch), \(chip)"
    }

    /// Third-party code in the app. The licenses require their text to be shipped with it.
    struct Acknowledgement: Identifiable, Sendable {
        let name: String
        let url: URL
        /// Plain MIT with this copyright line, unless the license has a file of its own.
        var copyright = ""
        var licenseFile: String?
        var id: String { name }
        var license: String {
            if let licenseFile, let url = Bundle.main.url(forResource: licenseFile, withExtension: "txt"),
               let text = try? String(contentsOf: url, encoding: .utf8) {
                return text
            }
            return "\(copyright)\n\n\(AppInfo.mitTerms)"
        }
    }

    static let acknowledgements = [
        Acknowledgement(name: "Yams", url: URL(string: "https://github.com/jpsim/Yams")!, copyright: "Copyright (c) 2016 JP Simard."),
        Acknowledgement(name: "LibYAML", url: URL(string: "https://github.com/yaml/libyaml")!,
                        copyright: "Copyright (c) 2017-2020 Ingy döt Net\nCopyright (c) 2006-2016 Kirill Simonov"),
        Acknowledgement(name: "Sparkle", url: URL(string: "https://sparkle-project.org")!, licenseFile: "Sparkle-LICENSE"),
        Acknowledgement(name: "GitHub Octicons", url: URL(string: "https://github.com/primer/octicons")!, copyright: "Copyright (c) 2026 GitHub Inc."),
    ]

    private static let mitTerms = """
        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated \
        documentation files (the "Software"), to deal in the Software without restriction, including without limitation \
        the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and \
        to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of \
        the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO \
        THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE \
        AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF \
        CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS \
        IN THE SOFTWARE.
        """
}
