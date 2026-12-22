import AppKit
import GatekeeperKit
import Observation
import ServiceManagement

/// Preferences, permissions and history shared by the menu and the windows.
@MainActor
@Observable
final class AppModel {
    private enum Key {
        static let setupDone = "hasCompletedSetup"
        static let hidesIcon = "hidesMenuBarIcon"
        static let requiresAuthentication = "requiresAuthentication"
    }

    /// While paused, no prompts appear. Deliberately not saved: a restart
    /// always turns protection prompts back on.
    var isPaused = false

    var hasCompletedSetup: Bool {
        didSet { UserDefaults.standard.set(hasCompletedSetup, forKey: Key.setupDone) }
    }
    var hidesMenuBarIcon: Bool {
        didSet { UserDefaults.standard.set(hidesMenuBarIcon, forKey: Key.hidesIcon) }
    }
    /// Ask for Touch ID or the login password after Allow is clicked.
    var requiresAuthentication: Bool {
        didSet { UserDefaults.standard.set(requiresAuthentication, forKey: Key.requiresAuthentication) }
    }
    private(set) var hasFullDiskAccess = false
    private(set) var opensAtLogin = false
    private(set) var decisions: [Decision] = []
    /// The most recent problem to show in Settings.
    var errorMessage: String?

    @ObservationIgnored private var history: DecisionHistory
    /// Processes that were already running when their app was blocked again.
    @ObservationIgnored private var reblockedProcesses: Set<pid_t> = []

    init() {
        let defaults = UserDefaults.standard
        hasCompletedSetup = defaults.bool(forKey: Key.setupDone)
        hidesMenuBarIcon = defaults.bool(forKey: Key.hidesIcon)
        requiresAuthentication = defaults.bool(forKey: Key.requiresAuthentication)
        history = DecisionHistory(
            fileURL: URL.applicationSupportDirectory.appending(path: "CancelOrAllow/history.json"))
        decisions = history.decisions
        refreshSystemStatus()
    }

    /// Called when a window becomes active, instead of polling.
    func refreshSystemStatus() {
        hasFullDiskAccess = FullDiskAccess.isGranted
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setOpensAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            errorMessage = "Open at Login could not be changed. \(error.localizedDescription)"
        }
        refreshSystemStatus()
    }

    // MARK: History

    func wasAlreadyAsked(about report: AppReport) -> Bool {
        history.contains(downloadKey: report.downloadKey)
    }

    func record(_ report: AppReport, allowed: Bool) {
        let decision = Decision(
            appName: report.name, path: report.url.path, downloadKey: report.downloadKey,
            wasAllowed: allowed, originalQuarantine: allowed ? report.quarantine?.rawValue : nil
        )
        updateHistory { try $0.record(decision) }
    }

    /// Puts the quarantine mark back, so macOS treats the app as new again.
    func undo(_ decision: Decision) {
        if let raw = decision.originalQuarantine, let mark = Quarantine(rawValue: raw),
           FileManager.default.fileExists(atPath: decision.path) {
            do {
                try mark.write(to: URL(fileURLWithPath: decision.path))
                let running = NSWorkspace.shared.runningApplications
                    .filter { $0.bundleURL?.path == decision.path }
                reblockedProcesses.formUnion(running.map(\.processIdentifier))
            } catch {
                errorMessage = "\(decision.appName) could not be blocked again. \(error.localizedDescription)"
                return
            }
        }
        updateHistory { try $0.remove(id: decision.id) }
    }

    /// An app that is still open when it is blocked again will quit later while
    /// quarantined, which looks exactly like a blocked launch. This tells the
    /// two apart. Asking also forgets the process, since its number is reused.
    func wasRunningWhenReblocked(_ processID: pid_t) -> Bool {
        reblockedProcesses.remove(processID) != nil
    }

    func clearHistory() { updateHistory { try $0.clear() } }

    private func updateHistory(_ change: (inout DecisionHistory) throws -> Void) {
        do { try change(&history) } catch {
            errorMessage = "The history could not be saved. \(error.localizedDescription)"
        }
        decisions = history.decisions
    }
}

/// Full Disk Access, which macOS lets only a person turn on.
enum FullDiskAccess {
    /// There is no API for this. The accepted test is whether a file that only
    /// Full Disk Access unlocks can be opened. Its contents are never read.
    static var isGranted: Bool {
        let path = URL.libraryDirectory.appending(path: "Application Support/com.apple.TCC/TCC.db").path
        let descriptor = open(path, O_RDONLY)
        guard descriptor >= 0 else { return false }
        close(descriptor)
        return true
    }

    static func openSettings() {
        let link = "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }
}
