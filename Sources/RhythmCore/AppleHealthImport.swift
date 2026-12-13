import Foundation
import GRDB
import SQLiteData

public enum AppleHealthDataKind: String, Sendable {
    case workout
}

public struct AppleHealthCheckpoint: Sendable {
    public let startDate: Date
    public let anchorData: Data

    public init(startDate: Date, anchorData: Data) {
        self.startDate = startDate
        self.anchorData = anchorData
    }
}

public enum AppleHealthBatch: Sendable {
    case workouts([Movement])

    var kind: AppleHealthDataKind {
        switch self {
        case .workouts: .workout
        }
    }
}

extension HealthStore {
    public func appleHealthCheckpoint(for kind: AppleHealthDataKind) throws -> AppleHealthCheckpoint? {
        try database.read { db in
            try Row.fetchOne(db, sql: """
                SELECT startDate, anchorData FROM appleHealthImportProgress WHERE kind = ?
                """, arguments: [kind.rawValue])
                .map { AppleHealthCheckpoint(startDate: $0["startDate"], anchorData: $0["anchorData"]) }
        }
    }

    public func applyAppleHealthBatch(
        _ batch: AppleHealthBatch,
        deleting ids: [UUID],
        checkpoint: AppleHealthCheckpoint
    ) throws {
        try database.write { db in
            switch batch {
            case .workouts(let workouts):
                for workout in workouts {
                    guard workout.source == .healthkit, workout.kind == .workout,
                          workout.hkUUID == workout.id else { throw ImportError.invalidSample }
                    try Movement.upsert { workout }.execute(db)
                }
                for id in ids {
                    try Movement
                        .where {
                            $0.hkUUID.eq(id) && $0.sourceValue.eq("healthkit") && $0.kindValue.eq("workout")
                        }
                        .delete()
                        .execute(db)
                }
            }
            try Self.saveCheckpoint(checkpoint, for: batch.kind, in: db)
        }
    }

    private static func saveCheckpoint(
        _ value: AppleHealthCheckpoint,
        for kind: AppleHealthDataKind,
        in db: Database
    ) throws {
        try db.execute(sql: """
            INSERT INTO appleHealthImportProgress (kind, startDate, anchorData)
            VALUES (?, ?, ?)
            ON CONFLICT(kind) DO UPDATE SET startDate = excluded.startDate, anchorData = excluded.anchorData
            """, arguments: [kind.rawValue, value.startDate, value.anchorData])
    }

    private enum ImportError: Error {
        case invalidSample
    }
}

extension DatabaseMigrator {
    mutating func registerAppleHealthMigration() {
        registerMigration("createAppleHealthImport") { db in
            try db.execute(sql: """
                CREATE TABLE "stateOfMind" (
                    "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
                    "timestamp" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                    "kind" INTEGER NOT NULL DEFAULT 0,
                    "valence" REAL NOT NULL DEFAULT 0,
                    "classification" INTEGER NOT NULL DEFAULT 0,
                    "labelValues" TEXT NOT NULL DEFAULT '',
                    "associationValues" TEXT NOT NULL DEFAULT '',
                    "sourceValue" TEXT NOT NULL DEFAULT 'healthkit',
                    "hkUUID" TEXT NOT NULL DEFAULT ''
                ) STRICT;
                CREATE INDEX "stateOfMind_timestamp" ON "stateOfMind" ("timestamp");
                CREATE INDEX "stateOfMind_hkUUID" ON "stateOfMind" ("hkUUID");

                CREATE TABLE "appleHealthImportProgress" (
                    "kind" TEXT PRIMARY KEY NOT NULL,
                    "startDate" TEXT NOT NULL,
                    "anchorData" BLOB NOT NULL
                ) STRICT;
                """)
        }
    }
}
