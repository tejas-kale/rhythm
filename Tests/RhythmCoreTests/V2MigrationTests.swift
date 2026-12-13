import Foundation
import GRDB
import RhythmCore
import Testing

private func makeLegacyV1Database(at url: URL) throws {
    let queue = try DatabaseQueue(path: url.path)
    defer { try? queue.close() }
    try queue.write { db in
        try db.execute(sql: """
            CREATE TABLE "grdb_migrations" ("identifier" TEXT NOT NULL PRIMARY KEY);
            INSERT INTO "grdb_migrations" ("identifier") VALUES ('createProgram'), ('createIntake'), ('createDailyCheckIns');

            CREATE TABLE "programs" (
                "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                "phase" INTEGER NOT NULL DEFAULT 1,
                "startedAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                "phaseStartedAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            ) STRICT;
            INSERT INTO "programs" ("id", "phase") VALUES ('00000000-0000-0000-0000-000000000001', 2);

            CREATE TABLE "intakes" (
                "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                "kind" TEXT NOT NULL DEFAULT 'meal',
                "occurredAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                "label" TEXT NOT NULL DEFAULT '',
                "liquidSugar" INTEGER NOT NULL DEFAULT 0,
                "wholeFood" INTEGER,
                "fermentedServing" INTEGER NOT NULL DEFAULT 0,
                "breaksFast" INTEGER NOT NULL DEFAULT 1,
                "plantSpecies" TEXT NOT NULL DEFAULT '[]',
                "slipContext" TEXT
            ) STRICT;
            INSERT INTO "intakes" ("id", "kind", "label")
            VALUES ('11111111-1111-1111-1111-111111111111', 'meal', 'Legacy dal');

            CREATE TABLE "dailyCheckIns" (
                "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                "day" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                "dayKey" TEXT NOT NULL DEFAULT ''
            ) STRICT;

            CREATE TABLE "sqlitedata_icloud_test" ("id" INTEGER PRIMARY KEY);
            """)
    }
}

private func utcCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

@Test func migrationExportsLegacyStoreBeforeDroppingOldTables() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let dbURL = directory.appending(path: "health-tracker.sqlite")
    let exportDir = directory.appending(path: "Backups")
    try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
    try makeLegacyV1Database(at: dbURL)

    let migrationDate = try Date.ISO8601FormatStyle().parse("2026-04-18T12:00:00Z")
    let store = try HealthStore(
        databaseURL: dbURL,
        migrationExportDirectory: exportDir,
        now: migrationDate,
        calendar: utcCalendar()
    )

    let exportURL = exportDir.appending(path: "rhythm-v1-export-2026-04-18.sqlite")
    #expect(FileManager.default.fileExists(atPath: exportURL.path))

    let exported = try DatabaseQueue(path: exportURL.path)
    defer { try? exported.close() }
    let snapshot = try exported.read { db in
        try (
            label: String.fetchOne(db, sql: "SELECT label FROM intakes"),
            phase: Int.fetchOne(db, sql: "SELECT phase FROM programs"),
            hasMigrations: db.tableExists("grdb_migrations"),
            hasSyncTable: db.tableExists("sqlitedata_icloud_test"),
            integrity: String.fetchOne(db, sql: "PRAGMA integrity_check")
        )
    }
    #expect(snapshot.label == "Legacy dal")
    #expect(snapshot.phase == 2)
    #expect(!snapshot.hasMigrations)
    #expect(!snapshot.hasSyncTable)
    #expect(snapshot.integrity == "ok")

    let migratedTables = try store.database.read { db in
        try Set(String.fetchAll(db, sql: "SELECT name FROM sqlite_schema WHERE type = 'table'"))
    }
    #expect(migratedTables.contains("intakes"))
    #expect(migratedTables.contains("targets"))
    #expect(!migratedTables.contains("programs"))
    #expect(!migratedTables.contains("dailyCheckIns"))

    let allInterval = DateInterval(start: .distantPast, end: .distantFuture)
    #expect(try store.intakes(in: allInterval).isEmpty)
}

@Test func migrationKeepsOldDataAndDropsNothingWhenExportFails() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

    let dbURL = directory.appending(path: "health-tracker.sqlite")
    try makeLegacyV1Database(at: dbURL)

    // Point the export directory at a regular file so writing the export must fail.
    let invalidExportDir = directory.appending(path: "not-a-directory")
    try Data("blocker".utf8).write(to: invalidExportDir)

    let migrationDate = try Date.ISO8601FormatStyle().parse("2026-04-18T12:00:00Z")
    #expect(throws: HealthStoreMigrationError.self) {
        _ = try HealthStore(
            databaseURL: dbURL,
            migrationExportDirectory: invalidExportDir,
            now: migrationDate,
            calendar: utcCalendar()
        )
    }

    let untouched = try DatabaseQueue(path: dbURL.path)
    defer { try? untouched.close() }
    let state = try untouched.read { db in
        try (
            label: String.fetchOne(db, sql: "SELECT label FROM intakes"),
            phase: Int.fetchOne(db, sql: "SELECT phase FROM programs"),
            hasDailyCheckIns: db.tableExists("dailyCheckIns"),
            hasTargets: db.tableExists("targets")
        )
    }
    #expect(state.label == "Legacy dal")
    #expect(state.phase == 2)
    #expect(state.hasDailyCheckIns)
    #expect(!state.hasTargets)
}

@Test func freshStoreInitializesDirectlyToV2WithoutWritingExport() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let exportDir = directory.appending(path: "Backups")
    try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)

    let migrationDate = try Date.ISO8601FormatStyle().parse("2026-04-18T12:00:00Z")
    let store = try HealthStore(
        databaseURL: directory.appending(path: "rhythm.sqlite"),
        migrationExportDirectory: exportDir,
        now: migrationDate,
        calendar: utcCalendar()
    )

    let exportFiles = try FileManager.default.contentsOfDirectory(atPath: exportDir.path)
    #expect(exportFiles.isEmpty)

    let defaults = try store.targets(for: migrationDate, calendar: utcCalendar())
    #expect(defaults.minIntakesPerDay == 2)
    #expect(defaults.maxIntakesPerDay == 3)
}
