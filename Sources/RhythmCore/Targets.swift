import Foundation
public import GRDB
import SQLiteData

@Table("targets")
public struct Targets: Identifiable, Equatable, Sendable {
    public static let defaultMinIntakesPerDay = 2
    public static let defaultMaxIntakesPerDay = 3
    public static let defaultFastingPassHours = 12
    public static let defaultFastingStretchHours = 14
    public static let defaultWeeklyHomeWorkouts = 3
    public static let defaultWeeklyBriskWalks = 2

    public let id: UUID
    public var effectiveFromDay: String
    public var minIntakesPerDay: Int
    public var maxIntakesPerDay: Int
    public var fastingPassHours: Int
    public var fastingStretchHours: Int
    public var weeklyHomeWorkouts: Int
    public var weeklyBriskWalks: Int
    public var portionRule: String
    public var createdAt: Date

    public static func defaults(
        effectiveFromDay: String = Calendar.current.civilDayKey(for: Date()),
        portionRule: String = "",
        createdAt: Date = Date()
    ) -> Targets {
        Targets(
            effectiveFromDay: effectiveFromDay,
            minIntakesPerDay: defaultMinIntakesPerDay,
            maxIntakesPerDay: defaultMaxIntakesPerDay,
            fastingPassHours: defaultFastingPassHours,
            fastingStretchHours: defaultFastingStretchHours,
            weeklyHomeWorkouts: defaultWeeklyHomeWorkouts,
            weeklyBriskWalks: defaultWeeklyBriskWalks,
            portionRule: portionRule,
            createdAt: createdAt
        )
    }

    public init(
        id: UUID = UUID(),
        effectiveFromDay: String,
        minIntakesPerDay: Int = Targets.defaultMinIntakesPerDay,
        maxIntakesPerDay: Int = Targets.defaultMaxIntakesPerDay,
        fastingPassHours: Int = Targets.defaultFastingPassHours,
        fastingStretchHours: Int = Targets.defaultFastingStretchHours,
        weeklyHomeWorkouts: Int = Targets.defaultWeeklyHomeWorkouts,
        weeklyBriskWalks: Int = Targets.defaultWeeklyBriskWalks,
        portionRule: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.effectiveFromDay = effectiveFromDay
        self.minIntakesPerDay = minIntakesPerDay
        self.maxIntakesPerDay = maxIntakesPerDay
        self.fastingPassHours = fastingPassHours
        self.fastingStretchHours = fastingStretchHours
        self.weeklyHomeWorkouts = weeklyHomeWorkouts
        self.weeklyBriskWalks = weeklyBriskWalks
        self.portionRule = portionRule
        self.createdAt = createdAt
    }
}

extension HealthStore {
    static let createTargetsTableSQL = """
        CREATE TABLE "targets" (
            "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
            "effectiveFromDay" TEXT NOT NULL DEFAULT '1970-01-01',
            "minIntakesPerDay" INTEGER NOT NULL DEFAULT 2,
            "maxIntakesPerDay" INTEGER NOT NULL DEFAULT 3,
            "fastingPassHours" INTEGER NOT NULL DEFAULT 12,
            "fastingStretchHours" INTEGER NOT NULL DEFAULT 14,
            "weeklyHomeWorkouts" INTEGER NOT NULL DEFAULT 3,
            "weeklyBriskWalks" INTEGER NOT NULL DEFAULT 2,
            "portionRule" TEXT NOT NULL DEFAULT '',
            "createdAt" TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) STRICT;
        CREATE INDEX "targets_effectiveFromDay" ON "targets" ("effectiveFromDay");
        """

    public func saveTargets(_ targets: Targets) throws {
        try database.write { db in
            try Targets.upsert { targets }.execute(db)
        }
    }

    @discardableResult
    public func updateTargets(
        minIntakesPerDay: Int,
        maxIntakesPerDay: Int,
        fastingPassHours: Int,
        fastingStretchHours: Int,
        weeklyHomeWorkouts: Int,
        weeklyBriskWalks: Int,
        portionRule: String,
        effectiveFrom date: Date = Date(),
        calendar: Calendar = .current,
        createdAt: Date = Date()
    ) throws -> Targets {
        let targets = Targets(
            effectiveFromDay: calendar.civilDayKey(for: date),
            minIntakesPerDay: minIntakesPerDay,
            maxIntakesPerDay: maxIntakesPerDay,
            fastingPassHours: fastingPassHours,
            fastingStretchHours: fastingStretchHours,
            weeklyHomeWorkouts: weeklyHomeWorkouts,
            weeklyBriskWalks: weeklyBriskWalks,
            portionRule: portionRule.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: createdAt
        )
        try saveTargets(targets)
        return targets
    }

    public func targets(for date: Date = Date(), calendar: Calendar = .current) throws -> Targets {
        let dayKey = calendar.civilDayKey(for: date)
        return try targets(forDayKey: dayKey)
    }

    public func targets(forDayKey dayKey: String) throws -> Targets {
        try database.read { db in
            try Self.fetchTargets(forDayKey: dayKey, db: db)
        }
    }

    public func targetsUpdates(
        for date: Date = Date(),
        calendar: Calendar = .current
    ) -> AsyncValueObservation<Targets> {
        let dayKey = calendar.civilDayKey(for: date)
        return ValueObservation.tracking { db in
            try Self.fetchTargets(forDayKey: dayKey, db: db)
        }
        .values(in: database)
    }

    public func allTargets() throws -> [Targets] {
        try database.read { db in
            try Targets
                .order { ($0.effectiveFromDay.asc(), $0.createdAt.asc(), $0.id.asc()) }
                .fetchAll(db)
        }
    }

    static func fetchTargets(forDayKey dayKey: String, db: Database) throws -> Targets {
        let active = try Targets
            .where { $0.effectiveFromDay <= dayKey }
            .order { ($0.effectiveFromDay.desc(), $0.createdAt.desc(), $0.id.desc()) }
            .fetchOne(db)
        if let active {
            return active
        }
        return Targets.defaults(effectiveFromDay: dayKey)
    }
}
