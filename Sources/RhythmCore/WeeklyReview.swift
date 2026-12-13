import Foundation

public struct WeeklyReviewWeek: Sendable, Equatable {
    public let interval: DateInterval
    public let key: String

    public var start: Date { interval.start }
    public var end: Date { interval.end }

    public static func containing(_ date: Date, calendar: Calendar = .current) -> Self {
        var mondayCalendar = calendar
        mondayCalendar.firstWeekday = 2
        let interval = mondayCalendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: mondayCalendar.startOfDay(for: date), duration: 0)
        return Self(interval: interval, key: calendar.civilDayKey(for: interval.start))
    }

    public static func latestCompleted(asOf date: Date = .now, calendar: Calendar = .current) -> Self {
        let current = containing(date, calendar: calendar)
        return containing(current.start.addingTimeInterval(-1), calendar: calendar)
    }
}
