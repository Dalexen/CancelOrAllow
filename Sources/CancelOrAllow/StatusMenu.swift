import AppKit
import Observation

/// The menu bar icon. It can be hidden, and prompts keep working without it.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let checkApp: () -> Void
    private let showSettings: () -> Void
    private let showSafetyGuide: () -> Void
    private var item: NSStatusItem?

    init(
        model: AppModel, checkApp: @escaping () -> Void,
        showSettings: @escaping () -> Void, showSafetyGuide: @escaping () -> Void
    ) {
        self.model = model
        self.checkApp = checkApp
        self.showSettings = showSettings
        self.showSafetyGuide = showSafetyGuide
    }

    /// Creates or removes the icon to match the preference, and keeps doing so.
    func install() {
        withObservationTracking {
            update(hidden: model.hidesMenuBarIcon, paused: model.isPaused)
        } onChange: { [weak self] in
            // onChange fires just before the value changes, so wait a turn.
            DispatchQueue.main.async { self?.install() }
        }
    }

    private func update(hidden: Bool, paused: Bool) {
        guard !hidden else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        if item == nil {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let menu = NSMenu()
            menu.delegate = self
            item?.menu = menu
        }
        item?.button?.image = NSImage(
            systemSymbolName: paused ? "hand.raised.slash" : "hand.raised",
            accessibilityDescription: paused ? "CancelOrAllow, paused" : "CancelOrAllow"
        )
    }

    /// The menu is built when it opens, so nothing has to keep it up to date.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Check an App…", #selector(check), to: menu)
        add(model.isPaused ? "Resume Prompts" : "Pause Prompts", #selector(togglePause), to: menu)
        menu.addItem(.separator())
        add("Is This App Safe?", #selector(guide), to: menu)
        add("Settings…", #selector(settings), to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit CancelOrAllow", action: #selector(NSApplication.terminate), keyEquivalent: "")
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu) {
        menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
    }

    @objc private func check() { checkApp() }
    @objc private func togglePause() { model.isPaused.toggle() }
    @objc private func guide() { showSafetyGuide() }
    @objc private func settings() { showSettings() }
}
