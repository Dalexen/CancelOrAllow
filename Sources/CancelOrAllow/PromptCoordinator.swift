import AppKit
import GatekeeperKit
import LocalAuthentication
import OSLog

/// Decides when to ask, shows one prompt at a time, and carries out the answer.
@MainActor
final class PromptCoordinator {
    enum Reason {
        /// macOS just refused to open the app.
        case blockedLaunch
        /// The app appeared in a watched folder.
        case newDownload
        /// The person picked the app in CancelOrAllow.
        case askedByPerson
    }

    private let model: AppModel
    private let windows: WindowManager
    private let log = Logger(subsystem: "dev.pages.cancelorallow", category: "prompt")
    /// Apps being inspected, waiting for a prompt, or being asked about.
    private var active: Set<URL> = []
    private var queue: [AppReport] = []
    private var isAsking = false

    init(model: AppModel, windows: WindowManager) {
        self.model = model
        self.windows = windows
    }

    /// Inspects an app and asks about it if macOS would refuse to open it.
    func consider(_ url: URL, reason: Reason) {
        guard reason == .askedByPerson || !model.isPaused else { return }
        guard active.insert(url).inserted else { return }
        Task {
            guard let report = await Self.inspect(url) else {
                active.remove(url)
                return
            }
            log.info("Verdict: \(report.verdict.rawValue, privacy: .public)")
            if reason == .askedByPerson, !report.verdict.needsPrompt {
                active.remove(url)
                windows.showSafetyGuide(for: report)
            } else if !report.verdict.needsPrompt
                || (reason == .newDownload && model.wasAlreadyAsked(about: report)) {
                active.remove(url)
            } else {
                queue.append(report)
                askNext()
            }
        }
    }

    private static func inspect(_ url: URL) async -> AppReport? {
        await Task.detached(priority: .userInitiated) { AppInspector.inspect(url) }.value
    }

    // MARK: Asking

    private func askNext() {
        guard !isAsking, !queue.isEmpty else { return }
        isAsking = true
        let report = queue.removeFirst()

        switch PermissionPrompt.ask(about: report) {
        case .allow:
            Task { await allow(report); finish(report) }
        case .cancel:
            model.record(report, allowed: false)
            finish(report)
        case .moveToTrash:
            moveToTrash(report)
            finish(report)
        case .learnMore:
            // The question stays open. The guide shows the same buttons.
            windows.showSafetyGuide(for: report) { [weak self] allowed in
                guard let self else { return }
                Task {
                    if allowed { await self.allow(report) } else { self.model.record(report, allowed: false) }
                    self.finish(report)
                }
            }
        }
    }

    private func finish(_ report: AppReport) {
        active.remove(report.url)
        isAsking = false
        // Let the current window close before the next prompt appears.
        DispatchQueue.main.async { self.askNext() }
    }

    // MARK: Acting

    private func allow(_ report: AppReport) async {
        // Checked here as well as in the interface, so that no future change
        // to a window can allow an app that macOS itself would never allow.
        guard report.verdict.canBeAllowed else { return }

        guard !report.isOnReadOnlyVolume else {
            PermissionPrompt.explain(
                "Copy “\(report.name)” to Applications first",
                "It is still on its disk image, which can't be changed. Drag it to your Applications folder and you'll be asked again."
            )
            return
        }
        if model.requiresAuthentication, await !authenticate(for: report.name) { return }

        // The app may have been replaced while the question was on screen.
        guard let current = await Self.inspect(report.url), current.hasSameContents(as: report) else {
            PermissionPrompt.explain(
                "“\(report.name)” changed while you were deciding",
                "It was not opened. Open it again to see an up-to-date prompt."
            )
            return
        }

        do {
            let url = report.url
            try await Task.detached { try Quarantine.remove(from: url) }.value
        } catch {
            log.error("Could not remove quarantine: \(error.localizedDescription, privacy: .public)")
            PermissionPrompt.explain(
                "“\(report.name)” could not be allowed",
                FullDiskAccess.isGranted
                    ? error.localizedDescription
                    : "CancelOrAllow needs Full Disk Access to do this. You can turn it on from CancelOrAllow's Settings."
            )
            if !FullDiskAccess.isGranted { windows.showSettings() }
            return
        }
        model.record(report, allowed: true)

        do {
            _ = try await NSWorkspace.shared.openApplication(at: report.url, configuration: .init())
        } catch {
            PermissionPrompt.explain("“\(report.name)” could not be opened", error.localizedDescription)
        }
    }

    private func authenticate(for name: String) async -> Bool {
        let reason = "allow “\(name)” to open"
        return (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }

    private func moveToTrash(_ report: AppReport) {
        do {
            try FileManager.default.trashItem(at: report.url, resultingItemURL: nil)
        } catch {
            PermissionPrompt.explain("“\(report.name)” could not be moved to the Trash", error.localizedDescription)
        }
    }
}
