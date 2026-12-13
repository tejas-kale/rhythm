import Foundation
public import GRDB
import SQLiteData

public enum IntakeKind: String, CaseIterable, Codable, Hashable, Sendable {
    case meal, snack, beverage

    public var title: String { rawValue.capitalized }

    public var icon: String {
        switch self {
        case .meal: "fork.knife"
        case .snack: "leaf"
        case .beverage: "cup.and.saucer"
        }
    }
}

@Table("intakes")
public struct Intake: Identifiable, Sendable {
    public let id: UUID
    @Column(as: IntakeKind.RawRepresentation.self)
    public var kind: IntakeKind
    public var occurredAt: Date
    public var label: String
    public var liquidSugar: Bool
    public var wholeFood: Bool?
    public var breaksFast: Bool

    public init(
        id: UUID = UUID(),
        kind: IntakeKind = .meal,
        occurredAt: Date = Date(),
        label: String = "",
        liquidSugar: Bool = false,
        wholeFood: Bool? = nil,
        breaksFast: Bool = true
    ) {
        self.id = id
        self.kind = kind
        self.occurredAt = occurredAt
        self.label = label
        self.liquidSugar = liquidSugar
        self.wholeFood = wholeFood
        self.breaksFast = breaksFast
    }

    public var title: String { label.isEmpty ? kind.title : label }
}

extension HealthStore {
    static func registerIntakeMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration("createIntake") { db in
            try db.execute(sql: """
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
                CREATE INDEX "intakes_occurredAt" ON "intakes" ("occurredAt");
                """)
        }
    }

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
}
