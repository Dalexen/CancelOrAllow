import AppKit
import GatekeeperKit
import SwiftUI

/// Creates windows on demand and releases them when they close, so SwiftUI
/// holds no memory for windows nobody is looking at.
@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    private let model: AppModel
    private var settingsWindow: NSWindow?
    private var guideWindow: NSWindow?
    /// Set while the safety guide is answering a prompt.
    private var pendingAnswer: ((Bool) -> Void)?

    init(model: AppModel) { self.model = model }

    func showSettings() {
        model.refreshSystemStatus()
        if settingsWindow == nil {
            let view = SettingsView(model: model) { [weak self] in self?.showSafetyGuide(for: nil) }
            settingsWindow = makeWindow("CancelOrAllow", size: NSSize(width: 480, height: 600), view)
        }
        present(settingsWindow)
    }

    /// Shows the safety guide. With `onAnswer`, it also asks the question, and
    /// closing the window counts as Cancel.
    func showSafetyGuide(for report: AppReport?, onAnswer: ((Bool) -> Void)? = nil) {
        // Don't replace a guide that still has an open question.
        guard pendingAnswer == nil else { return present(guideWindow) }
        guideWindow?.close()
        pendingAnswer = onAnswer
        let answer: ((Bool) -> Void)? = onAnswer == nil ? nil : { [weak self] in self?.answer($0) }
        guideWindow = makeWindow(
            "Is This App Safe?", size: NSSize(width: 580, height: 680),
            SafetyGuideView(report: report, onAnswer: answer)
        )
        present(guideWindow)
    }

    private func answer(_ allowed: Bool) {
        let reply = pendingAnswer
        pendingAnswer = nil
        guideWindow?.close()
        reply?(allowed)
    }

    private func makeWindow(_ title: String, size: NSSize, _ content: some View) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.isReleasedWhenClosed = false // ARC releases it instead.
        window.delegate = self
        // Set the size before centering. SwiftUI would otherwise start at its
        // minimum size and grow later, leaving the window off center.
        window.setContentSize(size)
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // MARK: NSWindowDelegate

    /// Coming back from System Settings makes the window key again, which is
    /// the right moment to look for a newly granted permission.
    func windowDidBecomeKey(_ notification: Notification) { model.refreshSystemStatus() }

    func windowWillClose(_ notification: Notification) {
        let window = notification.object as? NSWindow
        if window === settingsWindow {
            settingsWindow = nil
            model.hasCompletedSetup = true
        } else if window === guideWindow {
            guideWindow = nil
            if pendingAnswer != nil { answer(false) }
        }
    }
}
