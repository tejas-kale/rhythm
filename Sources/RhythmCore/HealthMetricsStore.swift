import Foundation
public import GRDB
import SQLiteData

extension HealthStore {
    public func movements() throws -> [Movement] {
        try database.read(Self.fetchMovements)
    }

    static func fetchMovements(_ db: Database) throws -> [Movement] {
        try Movement.order { ($0.timestamp.desc(), $0.id.asc()) }.fetchAll(db)
    }

    public func saveMovementTick(_ tick: MovementTick) throws {
        try database.write { db in
            try MovementTick.upsert { tick }.execute(db)
        }
    }

    @discardableResult
    public func saveManualMovementTick(
        _ kind: MovementKind,
        on date: Date,
        calendar: Calendar = .current
    ) throws -> MovementTick {
        let tick = MovementTick(on: date, kind: kind, calendar: calendar)
        try saveMovementTick(tick)
        return tick
    }

    public func deleteMovementTick(id: UUID) throws {
        try database.write { db in
            try MovementTick.find(id).delete().execute(db)
        }
    }

    public func deleteManualMovementTick(
        _ kind: MovementKind,
        on date: Date,
        calendar: Calendar = .current
    ) throws {
        let dayKey = calendar.civilDayKey(for: date)
        try database.write { db in
            try db.execute(
                sql: "DELETE FROM movementTicks WHERE dayKey = ? AND kind = ?",
                arguments: [dayKey, kind.rawValue]
            )
        }
    }

    public func movementTicks(
        in week: WeeklyReviewWeek,
        calendar: Calendar = .current
    ) throws -> [MovementTick] {
        try database.read { db in
            try Self.fetchMovementTicks(in: week, calendar: calendar, db: db)
        }
    }

    public func weeklyMovementTally(
        for week: WeeklyReviewWeek,
        calendar: Calendar = .current
    ) throws -> WeeklyMovementTally {
        try database.read { db in
            try Self.fetchWeeklyMovementTally(for: week, calendar: calendar, db: db)
        }
    }

    public func weeklyMovementTally(
        containing date: Date = Date(),
        calendar: Calendar = .current
    ) throws -> WeeklyMovementTally {
        let week = WeeklyReviewWeek.containing(date, calendar: calendar)
        return try weeklyMovementTally(for: week, calendar: calendar)
    }

    public func weeklyMovementTallyUpdates(
        for week: WeeklyReviewWeek,
        calendar: Calendar = .current
    ) -> AsyncValueObservation<WeeklyMovementTally> {
        ValueObservation.tracking { db in
            try Self.fetchWeeklyMovementTally(for: week, calendar: calendar, db: db)
        }
        .values(in: database)
    }

    public func weeklyMovementTallyUpdates(
        containing date: Date = Date(),
        calendar: Calendar = .current
    ) -> AsyncValueObservation<WeeklyMovementTally> {
        let week = WeeklyReviewWeek.containing(date, calendar: calendar)
        return weeklyMovementTallyUpdates(for: week, calendar: calendar)
    }

    private static func dayKeyRange(
        for week: WeeklyReviewWeek,
        calendar: Calendar
    ) -> (startKey: String, endKey: String) {
        let startKey = calendar.civilDayKey(for: week.start)
        let lastMoment = max(week.start, week.end.addingTimeInterval(-1))
        let endKey = calendar.civilDayKey(for: lastMoment)
        return (startKey, endKey)
    }

    private static func fetchMovementTicks(
        in week: WeeklyReviewWeek,
        calendar: Calendar,
        db: Database
    ) throws -> [MovementTick] {
        let range = dayKeyRange(for: week, calendar: calendar)
        return try MovementTick
            .where { $0.dayKey >= range.startKey && $0.dayKey <= range.endKey }
            .order { ($0.dayKey.asc(), $0.kind.asc(), $0.id.asc()) }
            .fetchAll(db)
    }

    static func fetchWeeklyMovementTally(
        for week: WeeklyReviewWeek,
        calendar: Calendar,
        db: Database
    ) throws -> WeeklyMovementTally {
        let range = dayKeyRange(for: week, calendar: calendar)
        let healthWorkouts = try Movement
            .where { $0.timestamp >= week.start && $0.timestamp < week.end }
            .order { ($0.timestamp.asc(), $0.id.asc()) }
            .fetchAll(db)
        let manualTicks = try fetchMovementTicks(in: week, calendar: calendar, db: db)
        let targets = try fetchTargets(forDayKey: range.endKey, db: db)

        let homeCount = deduplicatedCount(
            for: .homeWorkout,
            healthWorkouts: healthWorkouts,
            manualTicks: manualTicks,
            calendar: calendar
        )
        let walkCount = deduplicatedCount(
            for: .briskWalk,
            healthWorkouts: healthWorkouts,
            manualTicks: manualTicks,
            calendar: calendar
        )

        return WeeklyMovementTally(
            week: week,
            homeWorkouts: homeCount,
            briskWalks: walkCount,
            homeWorkoutTarget: targets.weeklyHomeWorkouts,
            briskWalkTarget: targets.weeklyBriskWalks,
            manualTicks: manualTicks,
            healthWorkouts: healthWorkouts
        )
    }

    private static func deduplicatedCount(
        for kind: MovementKind,
        healthWorkouts: [Movement],
        manualTicks: [MovementTick],
        calendar: Calendar
    ) -> Int {
        var healthCountsByDay: [String: Int] = [:]
        for workout in healthWorkouts where workout.kind == kind {
            let dayKey = calendar.civilDayKey(for: workout.timestamp)
            healthCountsByDay[dayKey, default: 0] += 1
        }
        let manualDays = Set(manualTicks.filter { $0.kind == kind }.map(\.dayKey))
        let allDays = Set(healthCountsByDay.keys).union(manualDays)
        return allDays.reduce(0) { total, dayKey in
            let healthCount = healthCountsByDay[dayKey] ?? 0
            let manualCount = manualDays.contains(dayKey) ? 1 : 0
            return total + max(healthCount, manualCount)
        }
    }
}
