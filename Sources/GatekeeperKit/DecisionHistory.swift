import Foundation

/// One answer given in a prompt.
public struct Decision: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let appName: String
    public let path: String
    public let downloadKey: String
    public var wasAllowed: Bool
    /// The quarantine mark that was removed, so that Undo can restore it.
    public var originalQuarantine: String?

    public init(
        id: UUID = UUID(), date: Date = Date(), appName: String, path: String,
        downloadKey: String, wasAllowed: Bool, originalQuarantine: String?
    ) {
        self.id = id
        self.date = date
        self.appName = appName
        self.path = path
        self.downloadKey = downloadKey
        self.wasAllowed = wasAllowed
        self.originalQuarantine = originalQuarantine
    }
}

/// Stores past answers in a small JSON file that never leaves the Mac.
public struct DecisionHistory {
    /// Old entries are dropped so the file stays small forever.
    static let limit = 100

    private let fileURL: URL
    public private(set) var decisions: [Decision]

    public init(fileURL: URL) {
        self.fileURL = fileURL
        self.decisions = (try? Data(contentsOf: fileURL))
            .flatMap { try? JSONDecoder().decode([Decision].self, from: $0) } ?? []
    }

    /// Adds an answer, newest first, replacing earlier ones for the same path.
    public mutating func record(_ decision: Decision) throws {
        decisions.removeAll { $0.path == decision.path }
        decisions.insert(decision, at: 0)
        decisions = Array(decisions.prefix(Self.limit))
        try save()
    }

    public mutating func remove(id: Decision.ID) throws {
        decisions.removeAll { $0.id == id }
        try save()
    }

    public mutating func clear() throws {
        decisions = []
        try save()
    }

    /// Whether the person already answered for this download.
    public func contains(downloadKey: String) -> Bool {
        decisions.contains { $0.downloadKey == downloadKey }
    }

    private func save() throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try JSONEncoder().encode(decisions).write(to: fileURL, options: .atomic)
    }
}
