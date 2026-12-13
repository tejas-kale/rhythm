import Foundation
public import GRDB
import SQLiteData

public enum DayCheckState: String, Equatable, Hashable, Sendable {
    case unlogged
    case pass
    case fail
}

public enum IntakeCountCheck: String, Equatable, Hashable, Sendable {
    case unlogged
    case under
    case pass
    case over
}

public struct DayChecks: Identifiable, Equatable, Sendable {
    public var id: Date { day }
    public let day: Date
    public let targets: Targets
    public let intakeCount: Int
    public let intakeCheck: IntakeCountCheck
    public let fastingWindow: FastingWindow?
    public let fastingCheck: DayCheckState
    public let portionCheck: DayCheckState

    public var reachedFastingStretch: Bool {
        guard let fastingWindow,
              let endedAt = fastingWindow.endedAt,
              !fastingWindow.isCapped(asOf: endedAt) else {
            return false
        }
        return fastingWindow.duration(asOf: endedAt) >= Double(targets.fastingStretchHours) * 3_600
    }

    public func needsFastingBackfillCue(asOf date: Date) -> Bool {
        guard let fastingWindow else { return true }
        return !fastingWindow.isManual && fastingWindow.isCapped(asOf: date)
    }
}

extension HealthStore {
    public func dayChecks(
        in interval: DateInterval,
        asOf: Date = Date(),
        calendar: Calendar = .current
    ) throws -> [DayChecks] {
        try database.read { db in
            try Self.fetchDayChecks(in: interval, asOf: asOf, calendar: calendar, db: db)
        }
    }

    public func dayChecks(
        on date: Date,
        asOf: Date = Date(),
        calendar: Calendar = .current
    ) throws -> DayChecks? {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return nil }
        return try dayChecks(in: day, asOf: asOf, calendar: calendar).first
    }

    public func dayChecksUpdates(
        in interval: DateInterval,
        asOf: Date? = nil,
        calendar: Calendar = .current
    ) -> AsyncValueObservation<[DayChecks]> {
        ValueObservation.tracking { db in
            try Self.fetchDayChecks(in: interval, asOf: asOf ?? Date(), calendar: calendar, db: db)
        }
        .values(in: database)
    }

    static func fetchDayChecks(
        in interval: DateInterval,
        asOf: Date,
        calendar: Calendar,
        db: Database
    ) throws -> [DayChecks] {
        guard interval.duration > 0,
              var day = calendar.dateInterval(of: .day, for: interval.start),
              let previousStart = calendar.date(byAdding: .day, value: -1, to: day.start),
              let lastDay = calendar.dateInterval(of: .day, for: interval.end) else {
            return []
        }
        let end = lastDay.start == interval.end ? lastDay.start : lastDay.end
        let intakes = try fetchIntakes(
            in: DateInterval(start: previousStart, end: end),
            through: asOf,
            db: db
        )
        let intakesByDay = Dictionary(grouping: intakes) { calendar.startOfDay(for: $0.occurredAt) }

        var results: [DayChecks] = []
        var yesterday = previousStart
        while day.start < end {
            let dayIntakes = intakesByDay[day.start, default: []]
            let previousIntakes = intakesByDay[yesterday, default: []]
            let dayKey = calendar.civilDayKey(for: day.start)
            let targets = try Self.fetchTargets(forDayKey: dayKey, db: db)
            results.append(
                evaluateDayChecks(
                    day: day,
                    targets: targets,
                    intakes: dayIntakes,
                    previousIntakes: previousIntakes,
                    asOf: asOf
                )
            )
            yesterday = day.start
            guard let next = calendar.dateInterval(of: .day, for: day.end), next.start > day.start else {
                break
            }
            day = next
        }
        return results
    }

    private static func evaluateDayChecks(
        day: DateInterval,
        targets: Targets,
        intakes: [Intake],
        previousIntakes: [Intake],
        asOf: Date
    ) -> DayChecks {
        let count = intakes.count
        let intakeCheck: IntakeCountCheck
        if count == 0 {
            intakeCheck = .unlogged
        } else if count < targets.minIntakesPerDay {
            intakeCheck = .under
        } else if count > targets.maxIntakesPerDay {
            intakeCheck = .over
        } else {
            intakeCheck = .pass
        }

        let window = fastingWindow(
            day: day,
            intakes: intakes,
            previousIntakes: previousIntakes,
            asOf: asOf
        )

        let fastingCheck: DayCheckState
        if count == 0 {
            fastingCheck = .unlogged
        } else if let window, !window.isLive, window.isManual || !window.isCapped(asOf: asOf) {
            fastingCheck = window.duration(asOf: asOf) >= Double(targets.fastingPassHours) * 3_600 ? .pass : .fail
        } else {
            fastingCheck = .unlogged
        }

        let portionCheck: DayCheckState
        if count == 0 {
            portionCheck = .unlogged
        } else if intakes.contains(where: { $0.portionRating == .larger }) {
            portionCheck = .fail
        } else {
            portionCheck = .pass
        }

        return DayChecks(
            day: day.start,
            targets: targets,
            intakeCount: count,
            intakeCheck: intakeCheck,
            fastingWindow: window,
            fastingCheck: fastingCheck,
            portionCheck: portionCheck
        )
    }
}
