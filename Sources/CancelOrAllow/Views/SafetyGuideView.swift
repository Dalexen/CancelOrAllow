import GatekeeperKit
import SwiftUI

/// The "Learn More" window: how to judge an app, and what to do if it was bad.
struct SafetyGuideView: View {
    /// The app being asked about, if the guide was opened from a prompt.
    let report: AppReport?
    /// Present when the guide should offer Cancel and Allow.
    let onAnswer: ((Bool) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if let report { FindingsSection(report: report) }
                GuideSection(title: "Good signs", symbol: "checkmark.circle", tint: .green, points: [
                    "You went looking for this app, and got it from the developer's own website or the App Store.",
                    "macOS can name the developer, and it's the name you expected.",
                    "Other people discuss it in places the developer doesn't control.",
                ])
                GuideSection(title: "Warning signs", symbol: "exclamationmark.triangle", tint: .orange, points: [
                    "A pop-up, ad, email or caller told you to install it.",
                    "It claims to be an update for your browser, Flash or a video player.",
                    "It's a free copy of something that normally costs money.",
                    "It asks you to paste a command into Terminal, or for your password before it does anything.",
                    "The web address is slightly misspelled.",
                ])
                Text("A missing Apple check doesn't prove an app is bad. Many small open source projects don't pay for Apple's developer program. It means nobody has checked it for you. If you're unsure, choose Cancel. You can always open it later.")
                    .foregroundStyle(.secondary)
                ResourceSection(title: "Check before you open", resources: SafetyResource.checking)
                GuideSection(title: "If you already opened something bad", symbol: "cross.case", tint: .red, points: [
                    "Disconnect from Wi-Fi or unplug the network cable.",
                    "Quit the app, or force it to quit with Option-Command-Escape, then move it to the Trash.",
                    "In System Settings, open General, then Login Items & Extensions, and remove anything you don't recognize.",
                    "In Privacy & Security, turn off anything the app was given, such as Accessibility or Screen Recording.",
                    "From a different device, change your important passwords, starting with email, and turn on two-factor authentication.",
                    "If you entered card or bank details, call your bank using the number on your card.",
                    "If anything still seems wrong, back up your documents, then erase the Mac and reinstall macOS.",
                ])
                ResourceSection(title: "Where to get help", resources: SafetyResource.recovering)
            }
            .padding(28)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            if let report, let onAnswer {
                AnswerBar(canAllow: report.verdict.canBeAllowed, onAnswer: onAnswer)
            }
        }
        .frame(minWidth: 460, minHeight: 440)
    }
}

/// What CancelOrAllow found out about this particular app.
private struct FindingsSection: View {
    let report: AppReport

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: report.url.path))
                .resizable().frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(report.name).font(.title2.bold())
                Text(PermissionPrompt.details(for: report))
                Text(report.isNotarized ? "Checked by Apple: yes" : "Checked by Apple: no")
                Text(report.url.path)
                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}

private struct GuideSection: View {
    let title: LocalizedStringKey
    let symbol: String
    let tint: Color
    let points: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label { Text(title) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
                .font(.title3.bold())
            // The points are fixed text, so each one is its own identity.
            ForEach(points, id: \.self) { point in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "•").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(LocalizedStringKey(point))
                }
            }
        }
    }
}

private struct ResourceSection: View {
    let title: LocalizedStringKey
    let resources: [SafetyResource]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold())
            ForEach(resources) { resource in
                VStack(alignment: .leading, spacing: 2) {
                    Link(resource.title, destination: resource.url)
                    Text(LocalizedStringKey(resource.detail)).font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The same question as the prompt, kept in reach while reading.
private struct AnswerBar: View {
    let canAllow: Bool
    let onAnswer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Spacer()
            Button("Cancel") { onAnswer(false) }
                .keyboardShortcut(.cancelAction)
                .glassButton()
            if canAllow {
                Button("Allow") { onAnswer(true) }.glassButton()
            }
        }
        .controlSize(.large)
        .padding(14)
        .glassBar()
        .padding(12)
    }
}
