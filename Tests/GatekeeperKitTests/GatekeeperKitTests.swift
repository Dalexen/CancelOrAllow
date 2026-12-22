import Foundation
import Testing
@testable import GatekeeperKit

@Suite("Quarantine attribute")
struct QuarantineTests {
    @Test func parsesEveryField() throws {
        let value = try #require(Quarantine(rawValue: "0083;6b2a4038;Safari;4A522EEC"))
        #expect(value.flags == 0x83)
        #expect(value.agent == "Safari")
        #expect(value.eventID == "4A522EEC")
        #expect(value.date == Date(timeIntervalSince1970: 0x6b2a4038))
        #expect(!value.isUserApproved)
    }

    @Test func recognizesApproval() throws {
        #expect(try #require(Quarantine(rawValue: "00c3;0;Safari;X")).isUserApproved)
    }

    @Test func toleratesMissingFieldsAndRejectsGarbage() {
        #expect(Quarantine(rawValue: "0081;;;")?.agent == nil)
        #expect(Quarantine(rawValue: "0081") != nil)
        #expect(Quarantine(rawValue: "not a value") == nil)
        #expect(Quarantine(rawValue: "") == nil)
    }

    @Test func removesFromBundleWithoutFollowingLinks() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("A.app")
        let inner = app.appendingPathComponent("Contents/file")
        let outside = folder.appendingPathComponent("outside")
        try FileManager.default.createDirectory(
            at: inner.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: inner)
        try Data("x".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: app.appendingPathComponent("Contents/link"), withDestinationURL: outside)

        let mark = try #require(Quarantine(rawValue: "0083;0;Test;ID"))
        for url in [app, inner, outside] { try mark.write(to: url) }
        try Quarantine.remove(from: app)

        #expect(Quarantine.read(from: app) == nil)
        #expect(Quarantine.read(from: inner) == nil)
        #expect(Quarantine.read(from: outside)?.eventID == "ID")
    }
}

@Suite("Verdict")
struct VerdictTests {
    private func verdict(_ quarantined: Bool, _ state: AppInspector.SignatureState, _ accepts: Bool) -> Verdict {
        AppInspector.verdict(isQuarantined: quarantined, signature: state, gatekeeperAccepts: { accepts })
    }

    @Test func onlyUnverifiedAppsCanBeAllowed() {
        #expect(verdict(true, .valid, false) == .unverified)
        #expect(verdict(true, .unsigned, false) == .unverified)
        #expect(Verdict.unverified.canBeAllowed)
        for other in [Verdict.damaged, .revoked, .opensNormally] { #expect(!other.canBeAllowed) }
    }

    @Test func dangerousStatesWinOverGatekeeper() {
        #expect(verdict(true, .revoked, true) == .revoked)
        #expect(verdict(true, .damaged, true) == .damaged)
    }

    @Test func staysQuietWhenMacOSWould() {
        #expect(verdict(true, .valid, true) == .opensNormally)
        #expect(verdict(false, .unsigned, false) == .opensNormally)
    }
}

@Suite("Names and paths")
struct NameTests {
    @Test func stripsCharactersThatCouldDisguiseAName() {
        #expect(AppInspector.displayName(fileName: "Good\u{202E}ppa\nApp") == "GoodppaApp")
        #expect(AppInspector.displayName(fileName: String(repeating: "a", count: 200)).count == 60)
    }

    @Test func shortensCertificateNames() {
        #expect(AppInspector.developerName(
            fromCertificate: "Developer ID Application: Jane Doe (ABCDE12345)") == "Jane Doe")
        #expect(AppInspector.developerName(fromCertificate: "Software Signing") == "Software Signing")
    }

    @Test func findsOutermostApp() {
        #expect(AppPaths.outermostApp(in: "/Applications/A.app/Contents/B.app/x")?.path == "/Applications/A.app")
        #expect(AppPaths.outermostApp(in: "/Users/me/Downloads/notes.txt") == nil)
        #expect(AppPaths.outermostApp(in: "/Users/me/.app/x") == nil)
    }
}

@Suite("Decision history")
struct HistoryTests {
    @Test func savesReloadsAndStaysSmall() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("history.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        var history = DecisionHistory(fileURL: file)
        for index in 0..<150 {
            try history.record(Decision(
                appName: "App", path: "/\(index)", downloadKey: "\(index)",
                wasAllowed: true, originalQuarantine: nil))
        }
        let reloaded = DecisionHistory(fileURL: file)
        #expect(reloaded.decisions.count == DecisionHistory.limit)
        #expect(reloaded.contains(downloadKey: "149"))
        #expect(!reloaded.contains(downloadKey: "0"))
    }
}
