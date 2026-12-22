import CoreServices
import Foundation
import GatekeeperKit

/// Notices new apps arriving in the folders where people put them.
///
/// FSEvents delivers changes from the kernel in batches. Between batches this
/// class uses no processor time at all, however large the folders are.
@MainActor
final class DownloadMonitor {
    static var standardFolders: [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent("Downloads"),
            home.appendingPathComponent("Desktop"),
            home.appendingPathComponent("Applications"),
            URL(fileURLWithPath: "/Applications"),
        ]
    }

    /// How long an app must stay unchanged before it counts as fully copied.
    private static let settleTime: TimeInterval = 1.5

    private let folderPaths: Set<String>
    private let onNewApp: @MainActor (URL) -> Void
    private var stream: FSEventStreamRef?
    private var settling: [URL: DispatchWorkItem] = [:]

    /// The monitor lives as long as the app, so it is never stopped or freed.
    init(folders: [URL], onNewApp: @escaping @MainActor (URL) -> Void) {
        self.folderPaths = Set(folders.map(\.path))
        self.onNewApp = onNewApp

        let callback: FSEventStreamCallback = { _, info, _, paths, _, _ in
            guard let info,
                  let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String]
            else { return }
            let monitor = Unmanaged<DownloadMonitor>.fromOpaque(info).takeUnretainedValue()
            // Safe because the stream is scheduled on the main queue below.
            MainActor.assumeIsolated { monitor.handle(changedFolders: paths) }
        }
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        stream = FSEventStreamCreate(
            nil, callback, &context, folders.map(\.path) as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0, // Seconds to gather changes into one batch.
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagIgnoreSelf)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    private func handle(changedFolders paths: [String]) {
        var apps = Set<URL>()
        for path in paths {
            if let app = AppPaths.outermostApp(in: path) {
                apps.insert(app)
            } else {
                // Moving an app into a folder reports only the folder, so its
                // direct contents are listed. Subfolders are not searched.
                let folder = URL(fileURLWithPath: path)
                let items = (try? FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
                apps.formUnion(items.filter { $0.pathExtension.lowercased() == "app" }.map {
                    URL(fileURLWithPath: $0.path)
                })
            }
        }
        for app in apps where AppInspector.mightBeBlocked(app) { waitUntilSettled(app) }
    }

    /// Restarts the timer each time the app changes, so that a large app is
    /// only examined after the last file has arrived.
    private func waitUntilSettled(_ app: URL) {
        settling[app]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.settling[app] = nil
                self?.onNewApp(app)
            }
        }
        settling[app] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleTime, execute: work)
    }
}
