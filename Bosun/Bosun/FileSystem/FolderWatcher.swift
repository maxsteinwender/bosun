import CoreServices
import Foundation

/// Watches a folder and its subfolders via FSEvents and reports changes in batches.
///
/// FSEvents instead of a simple file handle, because editors like Claude Code save atomically
/// (write a temporary file, then rename it). A handle on the old file would not see that.
final class FolderWatcher {
    private var stream: FSEventStreamRef?
    private var debounceTask: Task<Void, Never>?
    private let debounce: Duration
    private let onChange: () -> Void

    /// - Parameters:
    ///   - debounce: wait time after the last event. One save often produces several events,
    ///     yet `onChange` should still fire only once.
    init(url: URL, debounce: Duration = .milliseconds(150), onChange: @escaping () -> Void) {
        self.debounce = debounce
        self.onChange = onChange
        start(watching: url.resolvingSymlinksInPath())
    }

    isolated deinit {
        stop()
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    private func start(watching url: URL) {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        // FSEvents is a C interface: the callback can't capture anything from its environment,
        // so the watcher is passed along as a raw pointer (`info`).
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            // The stream delivers on the main queue (see below), so we are on the main actor.
            MainActor.assumeIsolated {
                Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().scheduleChange()
            }
        }

        // Deliberately without `kFSEventStreamCreateFlagWatchRoot`: with it, FSEvents opens every parent folder,
        // so for repos under ~/Documents also that protected folder. This triggers the macOS privacy prompt
        // and blocks the main thread until it is answered. If the backlog folder is deleted,
        // Bosun still notices on the next reload.
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer
        )
        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            [url.path(percentEncoded: false)] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1,
            flags
        ) else { return }

        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    /// Restarts the debounce timer. `onChange` fires only after `debounce` of quiet.
    private func scheduleChange() {
        debounceTask?.cancel()
        debounceTask = Task { [debounce, onChange] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled else { return }
            onChange()
        }
    }
}
