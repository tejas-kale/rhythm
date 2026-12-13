import Foundation
public import GRDB
import SQLiteData

public struct NudgeClockTime: Codable, Equatable, Sendable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    public init(_ date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: components.hour ?? 0, minute: components.minute ?? 0)
    }

    public func date(on day: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }
}

public struct NudgePreferences: Codable, Equatable, Sendable {
    public static let defaultTime = NudgeClockTime(hour: 21, minute: 0)

    public var isEnabled: Bool
    public var time: NudgeClockTime

    public init(isEnabled: Bool = true, time: NudgeClockTime = NudgePreferences.defaultTime) {
        self.isEnabled = isEnabled
        self.time = time
    }
}

public struct NudgeOccurrence: Equatable, Identifiable, Sendable {
    public static let identifierPrefix = "health-tracker.nudge."
    public static let eveningIdentifierPrefix = "health-tracker.nudge.evening."

    public let id: String
    public let day: Date
    public let delivery: Date

    public init(id: String, day: Date, delivery: Date) {
        self.id = id
        self.day = day
        self.delivery = delivery
    }
}

public enum NudgeScheduler {
    public static func occurrences(
        after now: Date,
        preferences: NudgePreferences = NudgePreferences(),
        calendar: Calendar = .current,
        days: Int = 14,
        hasIntakeOnDay: (Date) -> Bool
    ) -> [NudgeOccurrence] {
        guard preferences.isEnabled, days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        var scheduled: [NudgeOccurrence] = []
        scheduled.reserveCapacity(days)
        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let delivery = preferences.time.date(on: day, calendar: calendar),
                  delivery > now else {
                continue
            }
            guard !hasIntakeOnDay(day) else { continue }
            let id = "\(NudgeOccurrence.eveningIdentifierPrefix)\(calendar.civilDayKey(for: day))"
            scheduled.append(NudgeOccurrence(id: id, day: day, delivery: delivery))
        }
        return scheduled
    }
}

extension HealthStore {
    public func hasIntake(on date: Date, calendar: Calendar = .current) throws -> Bool {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return false }
        return try database.read { db in
            try Intake
                .where { $0.occurredAt >= day.start && $0.occurredAt < day.end }
                .fetchOne(db) != nil
        }
    }

    public func scheduledEveningReminders(
        after now: Date = Date(),
        preferences: NudgePreferences = NudgePreferences(),
        calendar: Calendar = .current,
        days: Int = 14
    ) throws -> [NudgeOccurrence] {
        guard preferences.isEnabled, days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let windowEnd = calendar.date(byAdding: .day, value: days, to: today) else {
            return []
        }
        let intakeDays: Set<String> = try database.read { db in
            let intakes = try Intake
                .where { $0.occurredAt >= today && $0.occurredAt < windowEnd }
                .fetchAll(db)
            return Set(intakes.map { calendar.civilDayKey(for: $0.occurredAt) })
        }
        return NudgeScheduler.occurrences(
            after: now,
            preferences: preferences,
            calendar: calendar,
            days: days
        ) { day in
            intakeDays.contains(calendar.civilDayKey(for: day))
        }
    }

    public func nudgeJournalUpdates() -> AsyncValueObservation<Void> {
        ValueObservation.tracking { db in
            _ = try Int.fetchOne(db, sql: "SELECT count(*) FROM intakes")
        }
        .values(in: database)
    }
}
