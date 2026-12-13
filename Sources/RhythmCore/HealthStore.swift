import Foundation
public import GRDB
import SQLiteData

public enum HealthStoreMigrationError: Error, LocalizedError, Sendable {
    case exportFailed(underlying: String)

    public var errorDescription: String? {
        switch self {
        case .exportFailed(let underlying):
            "Couldn’t export your existing Rhythm v1 data before migrating (\(underlying)). Your old data was left untouched."
        }
    }
}

public final class HealthStore: Sendable {
    static let v2SchemaMigrationID = "createV2Schema"

    public let database: any DatabaseWriter
    public let databaseURL: URL
    public let syncEngine: SyncEngine?
    public let cloudKitSetupFailed: Bool

    public init(
        databaseURL: URL,
        cloudKitContainer: String? = nil,
        migrationExportDirectory: URL? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) throws {
        self.databaseURL = databaseURL
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let database = try DatabasePool(path: databaseURL.path)
        self.database = database

        if try Self.requiresV1Export(in: database) {
            let exportDirectory = migrationExportDirectory ?? databaseURL.deletingLastPathComponent()
            let exportURL = exportDirectory.appending(
                path: "rhythm-v1-export-\(calendar.civilDayKey(for: now)).sqlite"
            )
            do {
                try HealthDataExporter.exportSnapshot(from: database, to: exportURL)
            } catch {
                throw HealthStoreMigrationError.exportFailed(underlying: error.localizedDescription)
            }
        }

        var migrator = DatabaseMigrator()
        Self.registerV2SchemaMigration(in: &migrator)
        Self.registerUrgesMigration(in: &migrator)
        try migrator.migrate(database)

        if let cloudKitContainer {
            do {
                syncEngine = try SyncEngine(
                    for: database,
                    privateTables: Intake.self, Urge.self, Targets.self, Movement.self,
                    containerIdentifier: cloudKitContainer,
                    startImmediately: false
                )
                cloudKitSetupFailed = false
            } catch {
                syncEngine = nil
                cloudKitSetupFailed = true
            }
        } else {
            syncEngine = nil
            cloudKitSetupFailed = false
        }
    }

    private static func requiresV1Export(in database: DatabasePool) throws -> Bool {
        try database.read { db in
            if try db.tableExists("grdb_migrations") {
                let hasV2 = try String.fetchOne(
                    db,
                    sql: "SELECT identifier FROM grdb_migrations WHERE identifier = ?",
                    arguments: [v2SchemaMigrationID]
                ) != nil
                if hasV2 { return false }
            }
            let existingUserTables = try Int.fetchOne(
                db,
                sql: """
                    SELECT COUNT(*) FROM sqlite_schema
                    WHERE type = 'table'
                      AND name NOT LIKE 'sqlite_%'
                      AND name NOT GLOB 'sqlitedata_icloud_*'
                      AND name != 'grdb_migrations'
                    """
            ) ?? 0
            return existingUserTables > 0
        }
    }

    private static func registerV2SchemaMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration(v2SchemaMigrationID) { db in
            let legacyTables = [
                "programs",
                "phaseTransitions",
                "bodyMeasurements",
                "metricSettings",
                "plantSpeciesEdits",
                "dailyCheckIns",
                "stateOfMind",
                "weeklyReviews",
                "savedDishes",
                "dietaryProfiles",
                "intakePhotos",
                "intakeEnrichmentRuns",
                "effectiveIntakes",
                "intakes",
                "movements",
                "appleHealthImportProgress",
            ]
            for table in legacyTables {
                try db.execute(sql: "DROP TABLE IF EXISTS \"\(table)\"")
            }

            try db.execute(sql: createIntakesTableSQL)
            try db.execute(sql: createTargetsTableSQL)
            try db.execute(sql: """
                CREATE TABLE "movements" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "timestamp" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    "kindValue" TEXT NOT NULL DEFAULT 'workout',
                    "activity" TEXT NOT NULL DEFAULT '',
                    "durationSeconds" REAL,
                    "distanceMeters" REAL,
                    "steps" INTEGER,
                    "note" TEXT,
                    "sourceValue" TEXT NOT NULL DEFAULT 'manual',
                    "hkUUID" TEXT
                ) STRICT;
                CREATE INDEX "movements_timestamp" ON "movements" ("timestamp");
                CREATE INDEX "movements_hkUUID" ON "movements" ("hkUUID");

                CREATE TABLE "appleHealthImportProgress" (
                    "kind" TEXT PRIMARY KEY NOT NULL,
                    "startDate" TEXT NOT NULL,
                    "anchorData" BLOB NOT NULL
                ) STRICT;
                """)
        }
    }
}
