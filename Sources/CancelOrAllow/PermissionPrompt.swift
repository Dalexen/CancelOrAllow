import AppKit
import GatekeeperKit

/// The question itself, in the style of the privacy prompts built into macOS.
///
/// This is a real `NSAlert`, so macOS draws it. It therefore looks right on
/// every version, uses Liquid Glass on macOS 26 and later, and supports
/// VoiceOver, larger text and keyboard control without extra code.
@MainActor
enum PermissionPrompt {
    enum Answer { case allow, cancel, moveToTrash, learnMore }

    /// Allow stays disabled briefly, so that a click or key press meant for
    /// another window cannot approve an app by accident.
    private static let allowDelay: TimeInterval = 0.8

    static func ask(about report: AppReport) -> Answer {
        let alert = NSAlert()
        alert.icon = NSWorkspace.shared.icon(forFile: report.url.path)
        alert.messageText = title(for: report)
        alert.informativeText = details(for: report)

        let answers: [Answer]
        if report.verdict.canBeAllowed {
            let allow = alert.addButton(withTitle: "Allow")
            let cancel = alert.addButton(withTitle: "Cancel")
            // Return must never approve an app, so Allow has no shortcut.
            allow.keyEquivalent = ""
            cancel.keyEquivalent = "\u{1b}" // Escape
            allow.isEnabled = false
            let timer = Timer(timeInterval: allowDelay, repeats: false) { _ in
                MainActor.assumeIsolated { allow.isEnabled = true }
            }
            // The alert runs its own event loop, which this mode belongs to.
            RunLoop.main.add(timer, forMode: .modalPanel)
            answers = [.allow, .cancel, .learnMore]
        } else {
            alert.alertStyle = .critical
            alert.addButton(withTitle: "Move to Trash").keyEquivalent = ""
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
            answers = [.moveToTrash, .cancel, .learnMore]
        }
        alert.addButton(withTitle: "Learn More…")

        let index = run(alert).rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return answers.indices.contains(index) ? answers[index] : .cancel
    }

    /// Reports a problem, with a single OK button.
    static func explain(_ title: String, _ details: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = details
        _ = run(alert)
    }

    private static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        alert.window.level = .modalPanel
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }

    // MARK: Wording

    static func title(for report: AppReport) -> String {
        switch report.verdict {
        case .unverified, .opensNormally: "Allow “\(report.name)” to open?"
        case .damaged: "“\(report.name)” is damaged or was changed"
        case .revoked: "“\(report.name)” is no longer trusted by Apple"
        }
    }

    static func details(for report: AppReport) -> String {
        let explanation = switch report.verdict {
        case .unverified:
            "Apple hasn't checked this app for malware, so macOS blocks it. Only allow it if you trust where it came from."
        case .damaged:
            "Its contents don't match its developer's signature. Delete it and download a fresh copy from the developer."
        case .revoked:
            "Its certificate was withdrawn, which often means malware was found. Don't open it."
        case .opensNormally:
            "macOS will open this app normally."
        }
        return [explanation, developer(for: report), origin(for: report)]
            .compactMap { $0 }.joined(separator: "\n\n")
    }

    static func developer(for report: AppReport) -> String {
        switch report.signer {
        case .none: "Developer: unknown (not signed)"
        case .anonymous: "Developer: unknown (no verified identity)"
        case .identified(let name, _): "Developer: \(name)"
        }
    }

    static func origin(for report: AppReport) -> String? {
        switch (report.quarantine?.agent, report.sourceHost) {
        case let (agent?, host?): "Downloaded with \(agent) from \(host)"
        case let (agent?, nil): "Downloaded with \(agent)"
        case let (nil, host?): "Downloaded from \(host)"
        case (nil, nil): nil
        }
    }
}
