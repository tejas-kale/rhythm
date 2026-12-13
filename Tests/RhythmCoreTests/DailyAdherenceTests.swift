import Foundation
import RhythmCore
import Testing

private func withFastingStore(
    _ example: (HealthStore, Calendar, Date) throws -> Void
) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try HealthStore(databaseURL: folder.appending(path: "health.sqlite"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let today = try Date.ISO8601FormatStyle().parse("2026-04-10T00:00:00Z")
    try example(store, calendar, today)
}

@Test func overnightFastBelongsToTheDayItEndsAndIgnoresPlainCoffee() throws {
    try withFastingStore { store, calendar, today in
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let dinner = yesterday.addingTimeInterval(19 * 3_600)
        let coffee = today.addingTimeInterval(6 * 3_600)
        let breakfast = today.addingTimeInterval(9 * 3_600)
        try store.saveIntake(Intake(occurredAt: dinner))
        try store.saveIntake(Intake(kind: .beverage, occurredAt: coffee, label: "Black coffee", breaksFast: false))
        try store.saveIntake(Intake(occurredAt: breakfast))

        #expect(try store.fastingWindow(on: yesterday, asOf: breakfast, calendar: calendar) == nil)
        let fast = try #require(try store.fastingWindow(on: today, asOf: breakfast, calendar: calendar))
        #expect(fast.day == today)
        #expect(fast.startedAt == dinner)
        #expect(fast.endedAt == breakfast)
        #expect(fast.duration(asOf: breakfast) == 14 * 3_600)
    }
}

@Test func aLongLiveFastIsCappedAtDisplayLimit() throws {
    try withFastingStore { store, calendar, today in
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let afternoon = today.addingTimeInterval(15 * 3_600)
        try store.saveIntake(Intake(occurredAt: yesterday.addingTimeInterval(18 * 3_600)))

        let live = try #require(try store.fastingWindow(on: today, asOf: afternoon, calendar: calendar))
        #expect(live.isLive)
        #expect(live.isCapped(asOf: afternoon))
        #expect(live.duration(asOf: afternoon) == 18 * 3_600)
    }
}
