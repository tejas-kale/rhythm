import Foundation
public import GRDB
import SQLiteData

public enum PortionRating: String, CaseIterable, Codable, Hashable, Sendable {
    case smaller = "smaller"
    case asPlanned = "as_planned"
    case larger = "larger"

    public var title: String {
        switch self {
        case .smaller: "Smaller than planned"
        case .asPlanned: "As planned"
        case .larger: "Larger than planned"
        }
    }

    public var shortTitle: String {
        switch self {
        case .smaller: "Smaller"
        case .asPlanned: "As planned"
        case .larger: "Larger"
        }
    }
}

@Table("intakes")
public struct Intake: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var occurredAt: Date
    @Column(as: PortionRating.RawRepresentation.self)
    public var portionRating: PortionRating
    public var note: String?

    public init(
        id: UUID = UUID(),
        occurredAt: Date = Date(),
        portionRating: PortionRating = .asPlanned,
        note: String? = nil
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.portionRating = portionRating
        self.note = note
    }
}

public struct CurrentFast: Equatable, Sendable {
    public let startedAt: Date
    public let asOf: Date

    public var elapsed: TimeInterval {
        max(0, asOf.timeIntervalSince(startedAt))
    }

    public var hours: Double {
        elapsed / 3_600
    }

    public init(startedAt: Date, asOf: Date) {
        self.startedAt = startedAt
        self.asOf = asOf
    }
}

extension HealthStore {
    static let createIntakesTableSQL = """
        CREATE TABLE "intakes" (
            "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
            "occurredAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            "portionRating" TEXT NOT NULL DEFAULT 'as_planned',
            "note" TEXT
        ) STRICT;
        CREATE INDEX "intakes_occurredAt" ON "intakes" ("occurredAt");
        """

    public func intake(id: UUID) throws -> Intake? {
        try database.read { try Intake.find(id).fetchOne($0) }
    }

    public func intakes(in interval: DateInterval) throws -> [Intake] {
        try database.read { try Self.fetchIntakes(in: interval, db: $0) }
    }

    public func intakeUpdates(in interval: DateInterval) -> AsyncValueObservation<[Intake]> {
        ValueObservation.tracking { try Self.fetchIntakes(in: interval, db: $0) }.values(in: database)
    }

    static func fetchIntakes(
        in interval: DateInterval,
        through cutoff: Date? = nil,
        db: Database
    ) throws -> [Intake] {
        let end = min(interval.end, cutoff ?? interval.end)
        return try Intake
            .where { $0.occurredAt >= interval.start && $0.occurredAt < interval.end && $0.occurredAt <= end }
            .order { ($0.occurredAt, $0.id) }
            .fetchAll(db)
    }

    public func saveIntake(_ intake: Intake) throws {
        try database.write { db in
            try Intake.upsert { intake }.execute(db)
        }
    }

    public func deleteIntake(id: UUID) throws {
        try database.write { db in
            try Intake.find(id).delete().execute(db)
        }
    }

    public func currentFast(asOf date: Date = Date()) throws -> CurrentFast? {
        try database.read { db in
            try Self.fetchCurrentFast(asOf: date, db: db)
        }
    }

    public func currentFastUpdates(asOf date: Date = Date()) -> AsyncValueObservation<CurrentFast?> {
        ValueObservation.tracking { db in
            try Self.fetchCurrentFast(asOf: date, db: db)
        }
        .values(in: database)
    }

    static func fetchCurrentFast(asOf date: Date, db: Database) throws -> CurrentFast? {
        let latest = try Intake
            .where { $0.occurredAt <= date }
            .order { ($0.occurredAt.desc(), $0.id.desc()) }
            .fetchOne(db)
        guard let latest else {
            return nil
        }
        return CurrentFast(startedAt: latest.occurredAt, asOf: date)
    }
}
