import Foundation
import GRDB
import SQLiteData

public struct FastingWindow: Sendable {
    public static let minimumHours: Double = 12
    public static let stretchHours: Double = 14
    public static let displayLimitHours: Double = 18

    public let day: Date
    public let startedAt: Date
    public let endedAt: Date?
    public let isManual: Bool

    public var isLive: Bool { endedAt == nil }

    public func duration(asOf date: Date = Date()) -> TimeInterval {
        min(elapsed(asOf: date), Self.displayLimitHours * 3_600)
    }

    public func isCapped(asOf date: Date = Date()) -> Bool {
        elapsed(asOf: date) > Self.displayLimitHours * 3_600
    }

    private func elapsed(asOf date: Date) -> TimeInterval {
        max(0, (endedAt ?? date).timeIntervalSince(startedAt))
    }
}

extension HealthStore {
    public func fastingWindow(
        on date: Date,
        asOf: Date = Date(),
        calendar: Calendar = .current
    ) throws -> FastingWindow? {
        guard let day = calendar.dateInterval(of: .day, for: date),
              let previousStart = calendar.date(byAdding: .day, value: -1, to: day.start) else {
            return nil
        }
        return try database.read { db in
            let intakes = try Self.fetchIntakes(
                in: DateInterval(start: previousStart, end: day.end),
                through: asOf,
                db: db
            )
            let intakesByDay = Dictionary(grouping: intakes) { calendar.startOfDay(for: $0.occurredAt) }
            return Self.fastingWindow(
                day: day,
                intakes: intakesByDay[day.start, default: []],
                previousIntakes: intakesByDay[previousStart, default: []],
                asOf: asOf
            )
        }
    }

    private static func fastingWindow(
        day: DateInterval,
        intakes: [Intake],
        previousIntakes: [Intake],
        asOf: Date
    ) -> FastingWindow? {
        guard let last = previousIntakes.last(where: isCaloric) else { return nil }
        if let first = intakes.first(where: isCaloric) {
            return FastingWindow(day: day.start, startedAt: last.occurredAt, endedAt: first.occurredAt, isManual: false)
        }
        guard day.start <= asOf, asOf < day.end else { return nil }
        return FastingWindow(day: day.start, startedAt: last.occurredAt, endedAt: nil, isManual: false)
    }

    private static func isCaloric(_ intake: Intake) -> Bool {
        intake.kind != .beverage || intake.liquidSugar || intake.breaksFast
    }
}
