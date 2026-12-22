import Darwin
import Foundation
import Security

/// Works out who made an app and whether Gatekeeper would refuse it.
///
/// Inspection only reads. It never runs any code from the app. It can take a
/// moment for big apps, because the signature covers every file, so call it
/// away from the main thread.
public enum AppInspector {
    /// Inspects the app bundle at `url`, or returns `nil` if it is not an app.
    public static func inspect(_ url: URL) -> AppReport? {
        // Bundle(url:) caches its result for the life of the process, which
        // would hide changes made to the app. Reading the file avoids that.
        let plistURL = url.appendingPathComponent("Contents/Info.plist")
        guard url.pathExtension.lowercased() == "app",
              let data = try? Data(contentsOf: plistURL),
              let info = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
        else { return nil }

        let quarantine = Quarantine.read(from: url)
        let volume = volumeFlags(of: url)
        let signature = readSignature(of: url)
        let isQuarantined = quarantine.map { !$0.isUserApproved } ?? volume.isQuarantined

        return AppReport(
            url: url,
            name: displayName(fileName: url.deletingPathExtension().lastPathComponent),
            bundleID: info["CFBundleIdentifier"] as? String,
            version: info["CFBundleShortVersionString"] as? String,
            quarantine: quarantine,
            sourceHost: sourceHost(of: url),
            signer: signature.signer,
            isNotarized: signature.isNotarized,
            verdict: verdict(
                isQuarantined: isQuarantined,
                signature: signature.state,
                // Only ask Gatekeeper when the answer matters: it starts a process.
                gatekeeperAccepts: { gatekeeperAccepts(url) }
            ),
            codeHash: signature.codeHash,
            isOnReadOnlyVolume: volume.isReadOnly
        )
    }

    /// A cheap check that filters out nearly every app before a full inspection.
    public static func mightBeBlocked(_ url: URL) -> Bool {
        if let quarantine = Quarantine.read(from: url) { return !quarantine.isUserApproved }
        return volumeFlags(of: url).isQuarantined
    }

    // MARK: Decision table

    enum SignatureState: Equatable { case valid, unsigned, damaged, revoked }

    /// Turns the individual findings into a verdict.
    static func verdict(
        isQuarantined: Bool,
        signature: SignatureState,
        gatekeeperAccepts: () -> Bool
    ) -> Verdict {
        // Gatekeeper leaves apps without a quarantine mark alone, and so do we.
        guard isQuarantined else { return .opensNormally }
        switch signature {
        case .revoked: return .revoked
        case .damaged: return .damaged
        case .valid, .unsigned: return gatekeeperAccepts() ? .opensNormally : .unverified
        }
    }

    /// Prepares an app's file name for use in a security prompt.
    ///
    /// The name is chosen by the app's author, so it is untrusted text. Control
    /// and text-direction characters could rearrange the wording of the prompt,
    /// and a very long name could push the important part out of view.
    static func displayName(fileName: String) -> String {
        let hidden = CharacterSet.controlCharacters.union(.newlines).union(.illegalCharacters)
        let cleaned = String(String.UnicodeScalarView(fileName.unicodeScalars.filter {
            !hidden.contains($0) && $0.properties.generalCategory != .format
        }))
        return cleaned.count > 60 ? cleaned.prefix(59) + "…" : cleaned
    }

    // MARK: Signature

    private struct Signature {
        var signer: Signer = .none
        var state: SignatureState = .unsigned
        var isNotarized = false
        var codeHash: String?
    }

    private static func readSignature(of url: URL) -> Signature {
        var signature = Signature()
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess,
              let code = staticCode
        else { return signature }

        let allArchitectures = SecCSFlags(rawValue: kSecCSCheckAllArchitectures)
        switch SecStaticCodeCheckValidity(code, allArchitectures, nil) {
        case errSecSuccess: signature.state = .valid
        case errSecCSUnsigned: return signature
        case OSStatus(CSSMERR_TP_CERT_REVOKED): signature.state = .revoked
        default: signature.state = .damaged
        }

        var information: CFDictionary?
        let details = SecCSFlags(rawValue: kSecCSSigningInformation)
        if SecCodeCopySigningInformation(code, details, &information) == errSecSuccess,
           let information = information as? [String: Any] {
            let hash = information[kSecCodeInfoUnique as String] as? Data
            signature.codeHash = hash?.map { String(format: "%02x", $0) }.joined()
            signature.signer = signer(from: information, code: code)
        }

        // Asking for revocation makes macOS contact Apple, exactly as opening
        // the app would. It is pointless without a developer certificate. Any
        // result except "revoked" is ignored, so being offline changes nothing.
        if signature.state == .valid, case .identified = signature.signer {
            let revocation = SecCSFlags.enforceRevocationChecks
            if SecStaticCodeCheckValidity(code, revocation, nil) == OSStatus(CSSMERR_TP_CERT_REVOKED) {
                signature.state = .revoked
            }
            signature.isNotarized = satisfies("notarized", code)
        }
        return signature
    }

    private static func signer(from information: [String: Any], code: SecStaticCode) -> Signer {
        guard let certificates = information[kSecCodeInfoCertificates as String] as? [SecCertificate],
              let leaf = certificates.first
        else { return .anonymous }
        // Anyone can create a certificate claiming to be "Apple" or "Adobe".
        // Only trust the name when the chain really leads to Apple.
        guard satisfies("anchor apple generic", code) else { return .anonymous }
        var commonName: CFString?
        SecCertificateCopyCommonName(leaf, &commonName)
        return .identified(
            name: developerName(fromCertificate: commonName as String? ?? "Unknown"),
            teamID: information[kSecCodeInfoTeamIdentifier as String] as? String
        )
    }

    /// "Developer ID Application: Jane Doe (ABCDE12345)" becomes "Jane Doe".
    static func developerName(fromCertificate commonName: String) -> String {
        var name = commonName
        if let colon = name.range(of: ": ") { name = String(name[colon.upperBound...]) }
        if let range = name.range(of: #" \([A-Z0-9]{10}\)$"#, options: .regularExpression) {
            name.removeSubrange(range)
        }
        return displayName(fileName: name)
    }

    /// Tests the code against a requirement in Apple's requirement language.
    private static func satisfies(_ requirement: String, _ code: SecStaticCode) -> Bool {
        var compiled: SecRequirement?
        guard SecRequirementCreateWithString(requirement as CFString, [], &compiled) == errSecSuccess
        else { return false }
        return SecStaticCodeCheckValidity(code, [], compiled) == errSecSuccess
    }

    // MARK: Gatekeeper

    /// Asks Gatekeeper itself, through Apple's `spctl` tool, so the answer
    /// always matches this version of macOS and any policy set on this Mac.
    private static func gatekeeperAccepts(_ url: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/spctl")
        // Arguments are passed as an array, never through a shell, so an app
        // name cannot inject a command.
        process.arguments = ["--assess", "--type", "execute", "--", url.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    // MARK: Origin and volume

    private static func sourceHost(of url: URL) -> String? {
        let properties = (try? url.resourceValues(forKeys: [.quarantinePropertiesKey]))?.quarantineProperties
        // The page is more recognizable than the file, which may be on a CDN.
        for key in [kLSQuarantineOriginURLKey, kLSQuarantineDataURLKey] {
            let value = properties?[key as String]
            let link = (value as? URL) ?? (value as? String).flatMap(URL.init(string:))
            if let host = link?.host(percentEncoded: true) { return host }
        }
        return nil
    }

    private static func volumeFlags(of url: URL) -> (isReadOnly: Bool, isQuarantined: Bool) {
        var info = statfs()
        guard statfs(url.path, &info) == 0 else { return (false, false) }
        return (info.f_flags & UInt32(MNT_RDONLY) != 0, info.f_flags & UInt32(MNT_QUARANTINE) != 0)
    }
}
