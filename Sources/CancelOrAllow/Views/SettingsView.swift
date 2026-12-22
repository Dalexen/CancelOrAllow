import GatekeeperKit
import SwiftUI

/// First-run setup, preferences and history in a single window.
struct SettingsView: View {
    @Bindable var model: AppModel
    let showSafetyGuide: () -> Void

    var body: some View {
        Form {
            PermissionSection(isGranted: model.hasFullDiskAccess)
            Section {
                Toggle("Open at login", isOn: Binding(
                    get: { model.opensAtLogin },
                    set: { model.setOpensAtLogin($0) }
                ))
                Toggle("Hide the menu bar icon", isOn: $model.hidesMenuBarIcon)
                Toggle("Require Touch ID or password to allow", isOn: $model.requiresAuthentication)
            } footer: {
                if model.hidesMenuBarIcon {
                    Text("To see this window again, open CancelOrAllow from your Applications folder.")
                }
            }
            HistorySection(decisions: model.decisions, undo: model.undo, clear: model.clearHistory)
            Section {
                Button("How to tell if an app is safe", action: showSafetyGuide)
                Link("Source code and updates", destination: SafetyResource.projectPage)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 440, minHeight: 420)
        .alert("Something went wrong", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {} message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// Explains Full Disk Access and leads to the switch only a person can flip.
private struct PermissionSection: View {
    let isGranted: Bool

    var body: some View {
        Section {
            if isGranted {
                Label("Full Disk Access is on", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Turn on Full Disk Access").font(.headline)
                    Text("This lets CancelOrAllow unblock apps you approve, wherever they are. It never reads your documents and never sends anything about you or your files anywhere.")
                        .foregroundStyle(.secondary)
                    Button("Open Full Disk Access Settings", action: FullDiskAccess.openSettings)
                        .glassButton()
                }
                .padding(.vertical, 4)
            }
        }
    }
}

private struct HistorySection: View {
    let decisions: [Decision]
    let undo: (Decision) -> Void
    let clear: () -> Void

    var body: some View {
        Section("Past answers") {
            if decisions.isEmpty {
                Text("Apps you cancel or allow will be listed here.").foregroundStyle(.secondary)
            } else {
                ForEach(decisions) { decision in
                    HistoryRow(
                        name: decision.appName, date: decision.date, wasAllowed: decision.wasAllowed,
                        undo: { undo(decision) }
                    )
                }
                Button("Clear List", action: clear)
            }
        }
    }
}

private struct HistoryRow: View {
    let name: String
    let date: Date
    let wasAllowed: Bool
    let undo: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(name)
                Text(date, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(wasAllowed ? "Allowed" : "Canceled").foregroundStyle(.secondary)
            Button(wasAllowed ? "Block Again" : "Forget", action: undo)
        }
    }
}
