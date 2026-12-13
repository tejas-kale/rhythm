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
    case workouts([AppleHealthWorkoutSample])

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
            case .workouts(let samples):
                for sample in samples {
                    guard sample.durationSeconds >= 0 else { throw ImportError.invalidSample }
                    guard let kind = MovementKind.classify(
                        workoutType: sample.activityType,
                        durationSeconds: sample.durationSeconds
                    ) else {
                        continue
                    }
                    let movement = Movement(
                        id: sample.id,
                        timestamp: sample.startedAt,
                        kind: kind,
                        durationSeconds: sample.durationSeconds,
                        hkUUID: sample.id
                    )
                    try Movement.upsert { movement }.execute(db)
                }
                for id in ids {
                    try Movement
                        .where { $0.hkUUID.eq(id) }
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
