import Foundation

/// Calls the `git` command line tool. Bosun uses it to commit exactly the files it has changed.
nonisolated enum GitClient {
    struct CommandError: LocalizedError, Equatable {
        let command: String
        let output: String

        var errorDescription: String? {
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: "\n").last ?? ""
            return detail.isEmpty ? String(localized: "git \(command) failed.") : "git \(command): \(detail)"
        }
    }

    /// The root directory of the repo containing `url`, or `nil` if it is not a Git repo.
    static func repoRoot(for url: URL) -> URL? {
        (try? findRepoRoot(for: url)) ?? nil
    }

    /// Like `repoRoot`, but throws if Git itself can't answer, e.g. because the repo belongs to another user.
    static func findRepoRoot(for url: URL) throws -> URL? {
        let folder = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
        do {
            let path = try run(["rev-parse", "--show-toplevel"], in: folder).trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty ? nil : URL(filePath: path, directoryHint: .isDirectory)
        } catch let error as CommandError where error.output.contains("not a git repository") {
            return nil
        }
    }

    /// Commits only the given paths, even if other things are staged (`--only`).
    /// Deleted or moved paths are included. Returns `false` if Git ignores all of the paths, so there is nothing to commit.
    @discardableResult
    static func commit(paths: [URL], message: String, in repoRoot: URL) throws -> Bool {
        let exists = { (path: URL) in FileManager.default.fileExists(atPath: path.path(percentEncoded: false)) }
        var present = paths.filter(exists).map { relativePath(of: $0, in: repoRoot) }
        let gone = paths.filter { !exists($0) }.map { relativePath(of: $0, in: repoRoot) }

        // Git rejects paths it has never seen, e.g. the old place of a file that was never committed.
        let staged = gone.filter { (try? run(["ls-files", "--error-unmatch", "--", $0], in: repoRoot)) != nil }
        do {
            try run(["add", "-A", "--"] + present + staged, in: repoRoot)
        } catch {
            // One ignored path makes the whole call fail. Go on with the others.
            let allowed = present.filter { (try? run(["check-ignore", "--quiet", "--", $0], in: repoRoot)) == nil }
            guard allowed.count < present.count else { throw error }
            present = allowed
            if !(present + staged).isEmpty { try run(["add", "-A", "--"] + present + staged, in: repoRoot) }
        }
        let committed = gone.filter { (try? run(["cat-file", "-e", "HEAD:\($0)"], in: repoRoot)) != nil }
        guard !(present + committed).isEmpty else { return false }
        try run(["commit", "--only", "-m", message, "--"] + present + committed, in: repoRoot, timeout: longTimeout)
        return true
    }

    /// Does the current branch have an upstream, i.e. a destination for `git push`?
    static func hasUpstream(in repoRoot: URL) -> Bool {
        (try? run(["rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], in: repoRoot)) != nil
    }

    static func hasRemote(in repoRoot: URL) -> Bool {
        (try? run(["remote"], in: repoRoot))?.isEmpty == false
    }

    /// Messages of the local commits that are not on the remote yet, newest first.
    static func unpushedSubjects(in repoRoot: URL) throws -> [String] {
        try run(["log", "--format=%s", "@{u}..HEAD"], in: repoRoot).split(separator: "\n").map(String.init)
    }

    /// Pushes the current branch. Never with `--force`.
    static func push(in repoRoot: URL) throws {
        try run(["push"], in: repoRoot, timeout: longTimeout)
    }

    // MARK: Sync with the remote

    /// Fetches from the current branch's remote. Changes nothing in the working directory.
    static func fetch(in repoRoot: URL, timeout: TimeInterval = 120) throws {
        try run(["fetch", "--quiet", "--no-tags"], in: repoRoot, timeout: timeout)
    }

    /// Address of the remote the current branch belongs to (else `origin`). `nil` without a remote.
    static func remoteURL(in repoRoot: URL) -> String? {
        let branch = (try? run(["rev-parse", "--abbrev-ref", "HEAD"], in: repoRoot))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let configured = (try? run(["config", "--get", "branch.\(branch).remote"], in: repoRoot))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let remote = configured.isEmpty ? "origin" : configured
        guard let url = try? run(["remote", "get-url", remote], in: repoRoot) else { return nil }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Fast-forwards the branch to the upstream, never with a merge commit.
    /// If that would overwrite local changes, Git aborts by itself and this throws.
    static func fastForward(in repoRoot: URL) throws {
        try run(["merge", "--ff-only", "--quiet", "@{u}"], in: repoRoot, timeout: longTimeout)
    }

    /// Rebases the local commits onto the upstream. On a conflict Bosun aborts the rebase,
    /// so the repo is exactly as before, and throws.
    static func rebaseOntoUpstream(in repoRoot: URL) throws {
        do {
            try run(["rebase", "--quiet", "@{u}"], in: repoRoot, timeout: longTimeout)
        } catch {
            _ = try? run(["rebase", "--abort"], in: repoRoot)
            throw error
        }
    }

    // MARK: Invocation

    /// Places Git can live: Command Line Tools, Xcode, Homebrew (Apple Silicon and Intel).
    private static let toolchainGitPaths = [
        "/Library/Developer/CommandLineTools/usr/bin/git",
        "/var/db/xcode_select_link/usr/bin/git",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
    ]
    private static let homebrewGitPaths = ["/opt/homebrew/bin/git", "/usr/local/bin/git"]

    /// This Mac's Git, or `nil` if none is installed.
    ///
    /// `/usr/bin/git` exists on every Mac, but without the Command Line Tools it is only a stub: every call
    /// then opens Apple's install dialog. So Bosun first checks whether there is a real Git behind it.
    static var executableURL: URL? {
        let exists = FileManager.default.isExecutableFile(atPath:)
        if toolchainGitPaths.contains(where: exists) { return URL(filePath: "/usr/bin/git") }
        return homebrewGitPaths.first(where: exists).map { URL(filePath: $0) }
    }

    /// Environment for Git: no prompts, English output (Bosun reads it) and a `PATH` with Homebrew.
    /// Apps launched from Finder don't know Homebrew, so hooks like `git-lfs` would fail.
    static func environment(from base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        var environment = base
        // Never wait for a password prompt nobody sees.
        environment["GIT_TERMINAL_PROMPT"] = "0"
        // And never for an editor, e.g. if a rebase wanted a message.
        environment["GIT_EDITOR"] = "true"
        environment["LC_ALL"] = "en_US.UTF-8"
        environment["LANGUAGE"] = nil
        let path = base["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let missing = ["/opt/homebrew/bin", "/usr/local/bin"].filter { !path.split(separator: ":").map(String.init).contains($0) }
        environment["PATH"] = ([path] + missing).joined(separator: ":")
        return environment
    }

    /// Hooks may run tests, and large files take a while. Only a hanging Git should ever reach this limit.
    static let longTimeout: TimeInterval = 600

    /// Runs `git <arguments>` and returns what it prints. Throws on a non-zero exit code.
    ///
    /// The output goes into files that are already deleted, not into pipes: a program started by a hook could keep
    /// a pipe open, and Bosun would wait for it forever.
    @discardableResult
    static func run(_ arguments: [String], in directory: URL, timeout: TimeInterval = 30) throws -> String {
        guard let executableURL else {
            throw CommandError(command: arguments.first ?? "", output: String(localized: "Git is not installed on this Mac."))
        }
        let process = Process()
        process.executableURL = executableURL
        // Signatures in the log would end up between the lines Bosun reads.
        process.arguments = ["-c", "log.showSignature=false"] + arguments
        process.currentDirectoryURL = directory
        process.environment = environment()
        process.standardInput = FileHandle.nullDevice

        let output = try outputFile()
        defer { try? output.close() }
        let errors = try outputFile()
        defer { try? errors.close() }
        process.standardOutput = output
        process.standardError = errors
        try process.run()

        // Emergency brake in case git hangs: first politely, then for good.
        let terminate = DispatchWorkItem { if process.isRunning { process.terminate() } }
        let kill = DispatchWorkItem { if process.isRunning { Darwin.kill(process.processIdentifier, SIGKILL) } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: terminate)
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 5, execute: kill)
        process.waitUntilExit()
        terminate.cancel()
        kill.cancel()

        let text = try readAll(output)
        guard process.terminationStatus == 0 else {
            // Warnings only matter if the call failed. Some reasons, like "nothing to commit", are in the normal output.
            throw CommandError(command: arguments.first ?? "", output: text + (try readAll(errors)))
        }
        return text
    }

    /// An open file without a name: it disappears as soon as nobody uses it any more.
    private static func outputFile() throws -> FileHandle {
        let url = FileManager.default.temporaryDirectory.appending(path: "bosun-git-\(UUID().uuidString)")
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try FileHandle(forUpdating: url)
    }

    private static func readAll(_ file: FileHandle) throws -> String {
        try file.seek(toOffset: 0)
        return String(decoding: try file.readToEnd() ?? Data(), as: UTF8.self)
    }

    /// Path of `url` relative to the repo root, even if one of the two goes through a symlink (e.g. `/var` →
    /// `/private/var`).
    static func relativePath(of url: URL, in root: URL) -> String {
        // The old place of a moved file no longer exists and can't be resolved. Its folder can.
        let exists = FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
        let resolved = exists ? url.standardizedFileURL.resolvingSymlinksInPath()
            : url.standardizedFileURL.deletingLastPathComponent().resolvingSymlinksInPath().appending(path: url.lastPathComponent)
        let path = resolved.path(percentEncoded: false)
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
    }
}
