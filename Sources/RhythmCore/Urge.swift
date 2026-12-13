import Foundation
public import GRDB
import SQLiteData

public enum UrgeTrigger: String, CaseIterable, Codable, Hashable, Sendable {
    case bored = "bored"
    case stressed = "stressed"
    case tired = "tired"
    case hungry = "hungry"
    case social = "social"
    case sawFood = "saw food"

    public var title: String {
        switch self {
        case .bored: "Bored"
        case .stressed: "Stressed"
        case .tired: "Tired"
        case .hungry: "Hungry"
        case .social: "Social"
        case .sawFood: "Saw food"
        }
    }

    public var accessibilitySlug: String {
        rawValue.replacingOccurrences(of: " ", with: "-")
    }
}

public enum UrgeOutcome: String, CaseIterable, Codable, Hashable, Sendable {
    case rodeItOut = "rode it out"
    case ateSomething = "ate something"
    case swappedIt = "swapped it"

    public var title: String {
        switch self {
        case .rodeItOut: "Rode it out"
        case .ateSomething: "Ate something"
        case .swappedIt: "Swapped it"
        }
    }

    public var accessibilitySlug: String {
        rawValue.replacingOccurrences(of: " ", with: "-")
    }
}

@Table("urges")
public struct Urge: Identifiable, Equatable, Sendable {
    public static let intensityRange = 1...5

    public let id: UUID
    public var occurredAt: Date
    public var cravedFood: String
    public var intensity: Int
    @Column(as: UrgeTrigger.RawRepresentation.self)
    public var trigger: UrgeTrigger
    @Column(as: UrgeOutcome.RawRepresentation.self)
    public var outcome: UrgeOutcome
    public var linkedIntakeID: UUID?

    public init(
        id: UUID = UUID(),
        occurredAt: Date = Date(),
        cravedFood: String = "",
        intensity: Int = 3,
        trigger: UrgeTrigger = .bored,
        outcome: UrgeOutcome = .rodeItOut,
        linkedIntakeID: UUID? = nil
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.cravedFood = cravedFood
        self.intensity = Self.clampedIntensity(intensity)
        self.trigger = trigger
        self.outcome = outcome
        self.linkedIntakeID = linkedIntakeID
    }

    static func clampedIntensity(_ value: Int) -> Int {
        Swift.min(Swift.max(value, intensityRange.lowerBound), intensityRange.upperBound)
    }
}

extension HealthStore {
    static let urgesMigrationID = "createUrges"

    static let createUrgesTableSQL = """
        CREATE TABLE "urges" (
            "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
            "occurredAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
            "cravedFood" TEXT NOT NULL DEFAULT '',
            "intensity" INTEGER NOT NULL DEFAULT 3,
            "trigger" TEXT NOT NULL DEFAULT 'bored',
            "outcome" TEXT NOT NULL DEFAULT 'rode it out',
            "linkedIntakeID" TEXT
        ) STRICT;
        CREATE INDEX "urges_occurredAt" ON "urges" ("occurredAt");
        """

    static func registerUrgesMigration(in migrator: inout DatabaseMigrator) {
        migrator.registerMigration(urgesMigrationID) { db in
            try db.execute(sql: createUrgesTableSQL)
        }
    }

    public func urge(id: UUID) throws -> Urge? {
        try database.read { try Urge.find(id).fetchOne($0) }
    }

    public func urges(in interval: DateInterval) throws -> [Urge] {
        try database.read { try Self.fetchUrges(in: interval, db: $0) }
    }

    public func urgeUpdates(in interval: DateInterval) -> AsyncValueObservation<[Urge]> {
        ValueObservation.tracking { try Self.fetchUrges(in: interval, db: $0) }.values(in: database)
    }

    static func fetchUrges(
        in interval: DateInterval,
        through cutoff: Date? = nil,
        db: Database
    ) throws -> [Urge] {
        let end = min(interval.end, cutoff ?? interval.end)
        return try Urge
            .where { $0.occurredAt >= interval.start && $0.occurredAt < interval.end && $0.occurredAt <= end }
            .order { ($0.occurredAt, $0.id) }
            .fetchAll(db)
    }

    public func saveUrge(_ urge: Urge) throws {
        var sanitized = urge
        sanitized.intensity = Urge.clampedIntensity(urge.intensity)
        try database.write { db in
            try Urge.upsert { sanitized }.execute(db)
        }
    }

    @discardableResult
    public func saveUrge(_ urge: Urge, linkedIntake: Intake) throws -> Urge {
        var linked = urge
        linked.intensity = Urge.clampedIntensity(urge.intensity)
        linked.linkedIntakeID = linkedIntake.id
        try database.write { db in
            try Intake.upsert { linkedIntake }.execute(db)
            try Urge.upsert { linked }.execute(db)
        }
        return linked
    }

    public func deleteUrge(id: UUID) throws {
        try database.write { db in
            try Urge.find(id).delete().execute(db)
        }
    }
}
