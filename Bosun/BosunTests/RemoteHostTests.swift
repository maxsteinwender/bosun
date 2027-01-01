import Foundation
import Testing
@testable import Bosun

/// Recognizes remote addresses in every notation Git knows.
struct RemoteHostTests {
    @Test func githubHttps() throws {
        let host = try #require(RemoteHost.parse("https://github.com/maxsteinwender/bosun.git"))
        #expect(host.provider == .github)
        #expect(host.path == "maxsteinwender/bosun")
        #expect(host.placeName == "GitHub")
        #expect(host.webURL?.absoluteString == "https://github.com/maxsteinwender/bosun")
    }

    @Test func githubScpAndSsh() throws {
        let scp = try #require(RemoteHost.parse("git@github.com:acme/acme-website.git"))
        #expect(scp.provider == .github)
        #expect(scp.path == "acme/acme-website")
        let ssh = try #require(RemoteHost.parse("ssh://git@github.com/acme/build-server.git"))
        #expect(ssh.provider == .github)
        #expect(ssh.path == "acme/build-server")
    }

    @Test func gitlabWithSubgroups() throws {
        let host = try #require(RemoteHost.parse("git@gitlab.com:acme/intern/design-prototypes/kundenportal-relaunch-prototyp-2026.git"))
        #expect(host.provider == .gitlab)
        #expect(host.path == "acme/intern/design-prototypes/kundenportal-relaunch-prototyp-2026")
        #expect(host.placeName == "GitLab")
        #expect(host.webURL?.absoluteString == "https://gitlab.com/acme/intern/design-prototypes/kundenportal-relaunch-prototyp-2026")
    }

    @Test func otherServerWithPortAndUser() throws {
        let host = try #require(RemoteHost.parse("ssh://git@git.example.org:2222/team/app.git"))
        #expect(host.provider == .other)
        #expect(host.host == "git.example.org")
        #expect(host.placeName == "git.example.org")
        #expect(host.webURL?.absoluteString == "https://git.example.org/team/app")
        let https = try #require(RemoteHost.parse("https://max@GitHub.com/max/app"))
        #expect(https.provider == .github)
        #expect(https.path == "max/app")
    }

    @Test func localFolderAndEmpty() throws {
        let local = try #require(RemoteHost.parse("/tmp/bosun-tests/remote"))
        #expect(local.provider == .local)
        #expect(local.webURL == nil)
        #expect(local.displayName == "Remote")
        #expect(RemoteHost.parse("file:///tmp/remote.git")?.provider == .local)
        #expect(RemoteHost.parse("  ") == nil)
    }
}
