import Foundation

/// What CancelOrAllow concluded about an app.
public enum Verdict: String, Codable, Equatable, Sendable {
    /// macOS will open the app without sending anyone to Privacy & Security.
    case opensNormally
    /// macOS will refuse the app because Apple has not checked it. This is the
    /// only verdict for which the prompt offers an Allow button.
    case unverified
    /// The app no longer matches its signature: it is corrupt or was altered.
    case damaged
    /// Apple or the developer withdrew the certificate, often due to malware.
    case revoked

    /// macOS offers "Open Anyway" only for unverified apps. CancelOrAllow keeps
    /// to the same limit: it shortens the path, it does not widen it.
    public var canBeAllowed: Bool { self == .unverified }

    /// Whether the person should see a prompt at all.
    public var needsPrompt: Bool { self != .opensNormally }
}

/// Who signed the app, as far as macOS can prove.
public enum Signer: Equatable, Sendable {
    /// No signature at all.
    case none
    /// Signed, but without any identity. Common for hobby and open source apps.
    case anonymous
    /// Signed with a certificate that Apple issued to a named developer.
    case identified(name: String, teamID: String?)
}

/// Everything that is known about an app at the time it was inspected.
public struct AppReport: Equatable, Sendable {
    public let url: URL
    public let name: String
    public let bundleID: String?
    public let version: String?
    public let quarantine: Quarantine?
    /// The website the app came from, if the browser recorded it.
    public let sourceHost: String?
    public let signer: Signer
    public let isNotarized: Bool
    public let verdict: Verdict
    /// Hash that identifies this exact signed code. `nil` for unsigned apps.
    public let codeHash: String?
    /// The app sits on a read-only disk, usually a mounted disk image.
    public let isOnReadOnlyVolume: Bool

    /// Identifies the download rather than the location, so moving an app from
    /// Downloads to Applications does not trigger the same question twice.
    public var downloadKey: String { quarantine?.eventID ?? url.path }

    /// Whether `other` describes the same app contents. Checked again right
    /// before allowing, in case the app was swapped while the prompt was open.
    public func hasSameContents(as other: AppReport) -> Bool {
        codeHash == other.codeHash
            && bundleID == other.bundleID
            && signer == other.signer
            && verdict == other.verdict
            && quarantine == other.quarantine
    }
}
