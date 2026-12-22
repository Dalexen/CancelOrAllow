import Darwin
import Foundation

/// The decoded value of the `com.apple.quarantine` extended attribute.
///
/// Browsers, mail clients and unarchivers attach this attribute to downloaded
/// files. Gatekeeper only examines an app on first launch when it is present.
/// The value has four fields separated by semicolons:
///
///     0083;6b2a4038;Safari;4A522EEC-DD82-403B-8C60-F2D4627270BD
///     │    │        │      └ identifier of the download event
///     │    │        └ app that performed the download
///     │    └ download time, as hexadecimal seconds since 1970
///     └ hexadecimal flags
public struct Quarantine: Equatable, Sendable {
    /// The name of the extended attribute.
    public static let attributeName = "com.apple.quarantine"

    /// The flag macOS sets once a person has approved the item.
    static let userApprovedFlag: UInt32 = 0x0040

    /// The attribute exactly as read. Kept so an approval can be undone.
    public let rawValue: String
    public let flags: UInt32
    public let date: Date?
    /// The downloading app, such as "Safari".
    public let agent: String?
    /// Survives copying the app between folders, which makes it a good
    /// identity for "I was already asked about this download".
    public let eventID: String?

    /// Whether the person already approved this item through macOS itself.
    public var isUserApproved: Bool { flags & Self.userApprovedFlag != 0 }

    /// Returns `nil` when the string is not a quarantine value.
    public init?(rawValue: String) {
        let fields = rawValue
            .trimmingCharacters(in: .controlCharacters.union(.whitespacesAndNewlines))
            .split(separator: ";", omittingEmptySubsequences: false)
            .map(String.init)
        guard let first = fields.first, let flags = UInt32(first, radix: 16) else { return nil }

        func field(_ index: Int) -> String? {
            fields.indices.contains(index) && !fields[index].isEmpty ? fields[index] : nil
        }
        self.rawValue = rawValue
        self.flags = flags
        self.date = field(1)
            .flatMap { UInt64($0, radix: 16) }
            .map { Date(timeIntervalSince1970: TimeInterval($0)) }
        self.agent = field(2)
        self.eventID = field(3)
    }

    // MARK: Reading and writing

    /// Reads the attribute from `url`, or returns `nil` if there is none.
    public static func read(from url: URL) -> Quarantine? {
        // XATTR_NOFOLLOW is used throughout so that a symbolic link can never
        // redirect us to a file outside the app we were asked about.
        let size = getxattr(url.path, attributeName, nil, 0, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        let count = getxattr(url.path, attributeName, &buffer, size, 0, XATTR_NOFOLLOW)
        guard count > 0 else { return nil }
        return Quarantine(rawValue: String(decoding: buffer.prefix(count), as: UTF8.self))
    }

    /// Writes this value back to `url`. Used to undo an approval.
    public func write(to url: URL) throws {
        let bytes = Array(rawValue.utf8)
        guard setxattr(url.path, Self.attributeName, bytes, bytes.count, 0, XATTR_NOFOLLOW) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Removes the attribute from an app bundle and everything inside it.
    ///
    /// Every item is attempted even if one fails, and the first failure is
    /// thrown at the end. Nothing except this single attribute is changed.
    public static func remove(from bundle: URL) throws {
        var firstError: Error?

        func strip(_ url: URL) {
            if removexattr(url.path, attributeName, XATTR_NOFOLLOW) != 0, errno != ENOATTR {
                firstError = firstError ?? POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }

        // FileManager's enumerator does not descend into symbolic links.
        let contents = FileManager.default.enumerator(
            at: bundle,
            includingPropertiesForKeys: nil,
            options: [],
            errorHandler: { _, error in
                firstError = firstError ?? error
                return true
            }
        )
        while let item = contents?.nextObject() as? URL { strip(item) }
        // The bundle itself goes last: until this point Gatekeeper still
        // treats the app as quarantined, so a crash midway fails safe.
        if firstError == nil { strip(bundle) }

        if let firstError { throw firstError }
    }
}
