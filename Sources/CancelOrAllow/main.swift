import AppKit
import GatekeeperKit

// CancelOrAllow starts here.
//
// AppKit's classic entry point is used instead of SwiftUI's `App` so that no
// window, scene or SwiftUI state exists while the app waits in the background.

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--inspect" {
    // Prints what CancelOrAllow thinks of an app, then exits. Changes nothing.
    let url = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
    guard let report = AppInspector.inspect(url) else {
        print("Not an app: \(url.path)")
        exit(1)
    }
    print("""
    name:      \(report.name)
    verdict:   \(report.verdict.rawValue)
    signer:    \(report.signer)
    notarized: \(report.isNotarized)
    download:  \(report.quarantine?.rawValue ?? "no quarantine mark")
    source:    \(report.sourceHost ?? "unknown")
    """)
    exit(0)
}

let application = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
application.delegate = delegate
application.run()
