import CryptoKit
import Darwin
import Foundation
import GRDB
import SQLiteData

public struct HealthDataExportArtifact: Sendable {
    public let url: URL
    fileprivate let workspace: URL
    fileprivate let fingerprint: String

    public func discard() throws {
        try FileManager.default.removeItem(at: workspace)
    }
}

public actor HealthDataExporter {
    private let store: HealthStore

    public init(store: HealthStore) {
        self.store = store
    }

    /// Builds a self-contained snapshot against one SQLite transactionally consistent view.
    public func prepare(
        at date: Date = .now,
        calendar: Calendar = .current
    ) throws -> HealthDataExportArtifact {
        let stem = "rhythm-" + calendar.civilDayKey(for: date)
        return try Self.prepareSnapshot(from: store.database, stem: stem)
    }

    static func exportSnapshot(
        from database: any DatabaseWriter,
        to destination: URL
    ) throws {
        let stem = destination.deletingPathExtension().lastPathComponent
        let artifact = try prepareSnapshot(from: database, stem: stem)
        defer { try? artifact.discard() }
        let folder = destination.deletingLastPathComponent()
        try replaceAtomically(destination, with: artifact.url, stagingIn: folder)
    }

    private static func prepareSnapshot(
        from database: any DatabaseWriter,
        stem: String
    ) throws -> HealthDataExportArtifact {
        let files = FileManager.default
        let workspace = files.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let sqlite = workspace.appending(path: stem + ".sqlite")
        try files.createDirectory(at: workspace, withIntermediateDirectories: false)
        do {
            try Task.checkCancellation()
            try database.writeWithoutTransaction { db in
                try db.execute(sql: "VACUUM INTO ?", arguments: [sqlite.path])
            }

            var configuration = Configuration()
            configuration.foreignKeysEnabled = false
            let snapshot = try DatabaseQueue(path: sqlite.path, configuration: configuration)
            try snapshot.write { db in
                try Self.cleanSnapshot(db)
            }
            try snapshot.writeWithoutTransaction { try $0.execute(sql: "VACUUM") }
            try snapshot.close()
            try Task.checkCancellation()
            let fingerprint = try Self.fingerprint(of: sqlite)
            return HealthDataExportArtifact(url: sqlite, workspace: workspace, fingerprint: fingerprint)
        } catch {
            try? files.removeItem(at: workspace)
            throw error
        }
    }

    public func save(_ artifact: HealthDataExportArtifact, to destination: URL) throws {
        let files = FileManager.default
        let staging = try files.url(
            for: .itemReplacementDirectory, in: .userDomainMask,
            appropriateFor: destination, create: true
        )
        defer { try? files.removeItem(at: staging) }
        try Self.replaceAtomically(destination, with: artifact.url, stagingIn: staging)
    }

    /// Backup dates and settings stay device-local. The fingerprint tracks cleaned domain data.
    public func backUp(
        to folder: URL,
        previousFingerprint: String?,
        force: Bool = false,
        at date: Date = .now,
        calendar: Calendar = .current
    ) throws -> BackupResult? {
        let artifact = try prepare(at: date, calendar: calendar)
        defer { try? artifact.discard() }
        guard force || previousFingerprint != artifact.fingerprint else { return nil }

        let destination = folder.appending(path: artifact.url.lastPathComponent)
        try Self.replaceAtomically(destination, with: artifact.url, stagingIn: folder)
        let pruningFailed: Bool
        do {
            try Self.pruneBackups(in: folder)
            pruningFailed = false
        } catch {
            pruningFailed = true
        }
        return BackupResult(url: destination, fingerprint: artifact.fingerprint, pruningFailed: pruningFailed)
    }

    public struct BackupResult: Sendable {
        public let url: URL
        public let fingerprint: String
        public let pruningFailed: Bool
    }

    private static func cleanSnapshot(_ db: Database) throws {
        let schemaVersion = try db.tableExists("grdb_migrations")
            ? (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM grdb_migrations") ?? 0)
            : 0
        let tables = try String.fetchAll(db, sql: """
            SELECT name FROM sqlite_schema WHERE type = 'table'
            AND (name GLOB 'sqlitedata_icloud_*' OR name IN ('appleHealthImportProgress', 'grdb_migrations'))
            ORDER BY name
            """)
        for table in tables {
            try db.drop(table: table)
        }
        try db.execute(sql: "PRAGMA user_version = \(schemaVersion)")
        if try db.tableExists("intakePhotos") {
            try db.execute(sql: "UPDATE intakePhotos SET jpegData = NULL WHERE jpegData IS NOT NULL")
        }
    }

    private static func replaceAtomically(_ destination: URL, with source: URL, stagingIn folder: URL) throws {
        let staged = folder.appending(path: ".rhythm-" + UUID().uuidString)
        let files = FileManager.default
        defer { try? files.removeItem(at: staged) }
        try files.copyItem(at: source, to: staged)
        try Task.checkCancellation()
        // The staging file and destination are on the same volume.
        guard Darwin.rename(staged.path, destination.path) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }

    private static func pruneBackups(in folder: URL) throws {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let candidates = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))
        let backups = try candidates.compactMap { file -> (url: URL, date: Substring)? in
            guard let match = file.lastPathComponent.wholeMatch(of: /(?:rhythm|health-tracker)-(\d{4}-\d{2}-\d{2})\.sqlite/) else {
                return nil
            }
            let values = try file.resourceValues(forKeys: keys)
            guard values.isRegularFile == true, values.isSymbolicLink != true else { return nil }
            return (file, match.output.1)
        }.sorted {
            if $0.date == $1.date {
                return $0.url.lastPathComponent > $1.url.lastPathComponent
            }
            return $0.date > $1.date
        }
        for file in backups.dropFirst(14) {
            try files.removeItem(at: file.url)
        }
    }

    private static func fingerprint(of url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
