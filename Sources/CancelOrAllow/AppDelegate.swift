import AppKit
import GatekeeperKit
import Observation

/// Connects the event monitors, the prompt, the windows and the menu.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private lazy var windows = WindowManager(model: model)
    private lazy var prompts = PromptCoordinator(model: model, windows: windows)
    private lazy var statusMenu = StatusMenu(
        model: model,
        checkApp: { [weak self] in self?.chooseAppToCheck() },
        showSettings: { [weak self] in self?.windows.showSettings() },
        showSafetyGuide: { [weak self] in self?.windows.showSafetyGuide(for: nil) }
    )
    private var launchMonitor: BlockedLaunchMonitor?
    private var downloadMonitor: DownloadMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusMenu.install()

        launchMonitor = BlockedLaunchMonitor { [weak self] url, processID in
            guard let self, !model.wasRunningWhenReblocked(processID) else { return }
            prompts.consider(url, reason: .blockedLaunch)
        }
        startDownloadMonitorWhenPermitted()

        if !model.hasCompletedSetup { windows.showSettings() }
    }

    /// Looking inside Downloads or Desktop without Full Disk Access would make
    /// macOS show a separate permission prompt for each folder, so this waits.
    /// Blocked launches are noticed either way.
    private func startDownloadMonitorWhenPermitted() {
        guard downloadMonitor == nil else { return }
        let isPermitted = withObservationTracking {
            model.hasFullDiskAccess
        } onChange: { [weak self] in
            // onChange fires just before the value changes, so wait a turn.
            DispatchQueue.main.async { self?.startDownloadMonitorWhenPermitted() }
        }
        guard isPermitted else { return }
        downloadMonitor = DownloadMonitor(folders: DownloadMonitor.standardFolders) { [weak self] url in
            self?.prompts.consider(url, reason: .newDownload)
        }
    }

    /// Opening the app while it is already running shows Settings. This is the
    /// way back in for anyone who hid the menu bar icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        windows.showSettings()
        return false
    }

    /// Handles apps dropped on the icon or sent through Finder's "Open With".
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { prompts.consider(url, reason: .askedByPerson) }
    }

    private func chooseAppToCheck() {
        let panel = NSOpenPanel()
        panel.title = "Choose an app to check"
        panel.prompt = "Check"
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            prompts.consider(url, reason: .askedByPerson)
        }
    }
}
