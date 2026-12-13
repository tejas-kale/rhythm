import Foundation
public import GRDB
import SQLiteData

public struct WeeklyReviewWeek: Sendable, Equatable, Hashable, Identifiable {
    public var id: String { key }
    public let interval: DateInterval
    public let key: String

    public var start: Date { interval.start }
    public var end: Date { interval.end }

    public func previous(calendar: Calendar = .current) -> Self {
        Self.containing(start.addingTimeInterval(-1), calendar: calendar)
    }

    public static func containing(_ date: Date, calendar: Calendar = .current) -> Self {
        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2
        let interval = mondayCalendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: mondayCalendar.startOfDay(for: date), duration: 0)
        return Self(interval: interval, key: calendar.civilDayKey(for: interval.start))
    }

    public static func latestCompleted(asOf date: Date = .now, calendar: Calendar = .current) -> Self {
        let current = containing(date, calendar: calendar)
        return current.previous(calendar: calendar)
    }
}

public struct PortionRatingCounts: Equatable, Sendable {
    public let smaller: Int
    public let asPlanned: Int
    public let larger: Int

    public var total: Int {
        smaller + asPlanned + larger
    }

    public init(smaller: Int, asPlanned: Int, larger: Int) {
        self.smaller = smaller
        self.asPlanned = asPlanned
        self.larger = larger
    }
}

public struct DailyFastingSummary: Identifiable, Equatable, Sendable {
    public var id: Date { day }
    public let day: Date
    public let hours: Double?
    public let check: DayCheckState
    public let reachedStretch: Bool
    public let isLive: Bool
    public let isCapped: Bool

    public init(
        day: Date,
        hours: Double?,
        check: DayCheckState,
        reachedStretch: Bool,
        isLive: Bool,
        isCapped: Bool
    ) {
        self.day = day
        self.hours = hours
        self.check = check
        self.reachedStretch = reachedStretch
        self.isLive = isLive
        self.isCapped = isCapped
    }
}

public struct WeeklyReview: Equatable, Sendable {
    public let week: WeeklyReviewWeek
    public let dayChecks: [DayChecks]
    public let loggedDaysCount: Int
    public let totalIntakes: Int
    public let averageIntakesPerDay: Double
    public let intakeCheckDaysPassed: Int
    public let fastingCheckDaysPassed: Int
    public let portionCheckDaysPassed: Int
    public let dailyFasting: [DailyFastingSummary]
    public let portionRatings: PortionRatingCounts
    public let movement: WeeklyMovementTally
    public let totalUrges: Int
    public let urgesByTrigger: [UrgeTrigger: Int]
    public let urgesByHour: [Int]
    public let urgesRodeItOutCount: Int
    public let urgesRodeItOutShare: Double?

    public init(
        week: WeeklyReviewWeek,
        dayChecks: [DayChecks],
        loggedDaysCount: Int,
        totalIntakes: Int,
        averageIntakesPerDay: Double,
        intakeCheckDaysPassed: Int,
        fastingCheckDaysPassed: Int,
        portionCheckDaysPassed: Int,
        dailyFasting: [DailyFastingSummary],
        portionRatings: PortionRatingCounts,
        movement: WeeklyMovementTally,
        totalUrges: Int,
        urgesByTrigger: [UrgeTrigger: Int],
        urgesByHour: [Int],
        urgesRodeItOutCount: Int,
        urgesRodeItOutShare: Double?
    ) {
        self.week = week
        self.dayChecks = dayChecks
        self.loggedDaysCount = loggedDaysCount
        self.totalIntakes = totalIntakes
        self.averageIntakesPerDay = averageIntakesPerDay
        self.intakeCheckDaysPassed = intakeCheckDaysPassed
        self.fastingCheckDaysPassed = fastingCheckDaysPassed
        self.portionCheckDaysPassed = portionCheckDaysPassed
        self.dailyFasting = dailyFasting
        self.portionRatings = portionRatings
        self.movement = movement
        self.totalUrges = totalUrges
        self.urgesByTrigger = urgesByTrigger
        self.urgesByHour = urgesByHour
        self.urgesRodeItOutCount = urgesRodeItOutCount
        self.urgesRodeItOutShare = urgesRodeItOutShare
    }
}

extension HealthStore {
    public func weeklyReview(
        for week: WeeklyReviewWeek,
        asOf: Date = Date(),
        calendar: Calendar = .current
    ) throws -> WeeklyReview {
        try database.read { db in
            try Self.fetchWeeklyReview(for: week, asOf: asOf, calendar: calendar, db: db)
        }
    }

    public func weeklyReview(
        containing date: Date = Date(),
        asOf: Date = Date(),
        calendar: Calendar = .current
    ) throws -> WeeklyReview {
        let week = WeeklyReviewWeek.containing(date, calendar: calendar)
        return try weeklyReview(for: week, asOf: asOf, calendar: calendar)
    }

    public func weeklyReviewUpdates(
        for week: WeeklyReviewWeek,
        asOf: Date? = nil,
        calendar: Calendar = .current
    ) -> AsyncValueObservation<WeeklyReview> {
        ValueObservation.tracking { db in
            try Self.fetchWeeklyReview(for: week, asOf: asOf ?? Date(), calendar: calendar, db: db)
        }
        .values(in: database)
    }

    public func weeklyReviewWeeks(
        asOf date: Date = Date(),
        calendar: Calendar = .current
    ) throws -> [WeeklyReviewWeek] {
        try database.read { db in
            try Self.fetchWeeklyReviewWeeks(asOf: date, calendar: calendar, db: db)
        }
    }

    public func weeklyReviewWeeksUpdates(
        asOf date: Date? = nil,
        calendar: Calendar = .current
    ) -> AsyncValueObservation<[WeeklyReviewWeek]> {
        ValueObservation.tracking { db in
            try Self.fetchWeeklyReviewWeeks(asOf: date ?? Date(), calendar: calendar, db: db)
        }
        .values(in: database)
    }

    static func fetchWeeklyReview(
        for week: WeeklyReviewWeek,
        asOf: Date,
        calendar: Calendar,
        db: Database
    ) throws -> WeeklyReview {
        let dayChecks = try fetchDayChecks(in: week.interval, asOf: asOf, calendar: calendar, db: db)
        let intakes = try fetchIntakes(in: week.interval, through: asOf, db: db)
        let urges = try fetchUrges(in: week.interval, through: asOf, db: db)
        let movement = try fetchWeeklyMovementTally(for: week, calendar: calendar, db: db)

        let loggedDaysCount = dayChecks.count { $0.intakeCount > 0 }
        let totalIntakes = intakes.count
        let averageIntakesPerDay = loggedDaysCount > 0
            ? Double(totalIntakes) / Double(loggedDaysCount)
            : 0

        let intakeCheckDaysPassed = dayChecks.count { $0.intakeCheck == .pass }
        let fastingCheckDaysPassed = dayChecks.count { $0.fastingCheck == .pass }
        let portionCheckDaysPassed = dayChecks.count { $0.portionCheck == .pass }

        let dailyFasting = dayChecks.map { dayCheck in
            let window = dayCheck.fastingWindow
            let hours = window.map { $0.duration(asOf: asOf) / 3_600 }
            return DailyFastingSummary(
                day: dayCheck.day,
                hours: hours,
                check: dayCheck.fastingCheck,
                reachedStretch: dayCheck.reachedFastingStretch,
                isLive: window?.isLive ?? false,
                isCapped: window?.isCapped(asOf: asOf) ?? false
            )
        }

        var smaller = 0
        var asPlanned = 0
        var larger = 0
        for intake in intakes {
            switch intake.portionRating {
            case .smaller: smaller += 1
            case .asPlanned: asPlanned += 1
            case .larger: larger += 1
            }
        }
        let portionRatings = PortionRatingCounts(smaller: smaller, asPlanned: asPlanned, larger: larger)

        var urgesByTrigger = Dictionary(uniqueKeysWithValues: UrgeTrigger.allCases.map { ($0, 0) })
        var urgesByHour = Array(repeating: 0, count: 24)
        var urgesRodeItOutCount = 0
        for urge in urges {
            urgesByTrigger[urge.trigger, default: 0] += 1
            let hour = calendar.component(.hour, from: urge.occurredAt)
            if (0..<24).contains(hour) {
                urgesByHour[hour] += 1
            }
            if urge.outcome == .rodeItOut {
                urgesRodeItOutCount += 1
            }
        }
        let totalUrges = urges.count
        let urgesRodeItOutShare = totalUrges > 0
            ? Double(urgesRodeItOutCount) / Double(totalUrges)
            : nil

        return WeeklyReview(
            week: week,
            dayChecks: dayChecks,
            loggedDaysCount: loggedDaysCount,
            totalIntakes: totalIntakes,
            averageIntakesPerDay: averageIntakesPerDay,
            intakeCheckDaysPassed: intakeCheckDaysPassed,
            fastingCheckDaysPassed: fastingCheckDaysPassed,
            portionCheckDaysPassed: portionCheckDaysPassed,
            dailyFasting: dailyFasting,
            portionRatings: portionRatings,
            movement: movement,
            totalUrges: totalUrges,
            urgesByTrigger: urgesByTrigger,
            urgesByHour: urgesByHour,
            urgesRodeItOutCount: urgesRodeItOutCount,
            urgesRodeItOutShare: urgesRodeItOutShare
        )
    }

    static func fetchWeeklyReviewWeeks(
        asOf date: Date,
        calendar: Calendar,
        db: Database
    ) throws -> [WeeklyReviewWeek] {
        let currentWeek = WeeklyReviewWeek.containing(date, calendar: calendar)
        var candidates: [Date] = []

        if let earliestIntake = try Intake.order(by: \.occurredAt).fetchOne(db) {
            candidates.append(earliestIntake.occurredAt)
        }
        if let earliestUrge = try Urge.order(by: \.occurredAt).fetchOne(db) {
            candidates.append(earliestUrge.occurredAt)
        }
        if let earliestMovement = try Movement.order(by: \.timestamp).fetchOne(db) {
            candidates.append(earliestMovement.timestamp)
        }
        if let earliestTick = try MovementTick.order(by: \.dayKey).fetchOne(db),
           let tickDate = Self.date(fromCivilDayKey: earliestTick.dayKey, calendar: calendar) {
            candidates.append(tickDate)
        }

        let earliestWeek: WeeklyReviewWeek
        if let earliestDate = candidates.min(), earliestDate < currentWeek.start {
            earliestWeek = WeeklyReviewWeek.containing(earliestDate, calendar: calendar)
        } else {
            earliestWeek = currentWeek
        }

        var weeks: [WeeklyReviewWeek] = []
        var cursor = currentWeek
        while cursor.start >= earliestWeek.start {
            weeks.append(cursor)
            if cursor.key == earliestWeek.key {
                break
            }
            let previous = cursor.previous(calendar: calendar)
            guard previous.start < cursor.start else { break }
            cursor = previous
        }
        return weeks
    }

    private static func date(fromCivilDayKey key: String, calendar: Calendar) -> Date? {
        let parts = key.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian.date(from: DateComponents(year: year, month: month, day: day))
    }
}
