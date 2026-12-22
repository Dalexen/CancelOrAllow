// swift-tools-version: 5.10
//
// CancelOrAllow has no third-party dependencies: everything comes from the
// frameworks that ship with macOS, so there is no supply chain to audit.

import PackageDescription

let package = Package(
    name: "CancelOrAllow",
    platforms: [.macOS(.v14)],
    targets: [
        // All security logic, with no user interface, so it can be unit tested.
        .target(name: "GatekeeperKit"),
        // The menu bar app: prompt, windows and system event monitors.
        .executableTarget(name: "CancelOrAllow", dependencies: ["GatekeeperKit"]),
        .testTarget(name: "GatekeeperKitTests", dependencies: ["GatekeeperKit"]),
    ]
)
