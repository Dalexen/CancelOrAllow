import AppKit
import GatekeeperKit

/// Notices when macOS has just refused to open an app.
///
/// When Gatekeeper blocks an app, macOS holds the new process, shows its "Not
/// Opened" message, and ends the process once the person dismisses it. That
/// end is announced to every app through a public notification, so there is no
/// need to poll, read system logs or install a system extension.
///
/// Normal apps quitting send the same notification. They are filtered out by
/// their quarantine mark, which costs a single attribute read.
@MainActor
final class BlockedLaunchMonitor {
    private var token: NSObjectProtocol?

    init(onBlocked: @escaping @MainActor (URL, pid_t) -> Void) {
        token = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            // The translocated path has to be resolved immediately: the
            // temporary copy it refers to disappears soon after the process.
            guard let app, let launched = app.bundleURL,
                  let url = AppPaths.resolvingTranslocation(launched),
                  AppInspector.mightBeBlocked(url)
            else { return }
            let processID = app.processIdentifier
            MainActor.assumeIsolated { onBlocked(url, processID) }
        }
    }
}
