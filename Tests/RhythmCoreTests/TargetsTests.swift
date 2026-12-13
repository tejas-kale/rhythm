import Foundation
import RhythmCore
import Testing

private func utcCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

@Test func targetsReturnDocumentedDefaultsBeforeAnyAreSaved() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let day = try Date.ISO8601FormatStyle().parse("2026-04-10T12:00:00Z")

    let targets = try store.targets(for: day, calendar: utcCalendar())
    #expect(targets.effectiveFromDay == "2026-04-10")
    #expect(targets.minIntakesPerDay == 2)
    #expect(targets.maxIntakesPerDay == 3)
    #expect(targets.fastingPassHours == 12)
    #expect(targets.fastingStretchHours == 14)
    #expect(targets.weeklyHomeWorkouts == 3)
    #expect(targets.weeklyBriskWalks == 2)
    #expect(targets.portionRule == "")
}

@Test func savingTargetsAddsEffectiveFromRecordsAndResolvesByDay() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let calendar = utcCalendar()

    let initial = Targets(
        effectiveFromDay: "2026-04-01",
        minIntakesPerDay: 2,
        maxIntakesPerDay: 3,
        fastingPassHours: 12,
        fastingStretchHours: 14,
        weeklyHomeWorkouts: 3,
        weeklyBriskWalks: 2,
        portionRule: "One normal plate, no seconds",
        createdAt: try Date.ISO8601FormatStyle().parse("2026-04-01T08:00:00Z")
    )
    let updated = Targets(
        effectiveFromDay: "2026-04-10",
        minIntakesPerDay: 2,
        maxIntakesPerDay: 2,
        fastingPassHours: 13,
        fastingStretchHours: 15,
        weeklyHomeWorkouts: 4,
        weeklyBriskWalks: 3,
        portionRule: "One bowl",
        createdAt: try Date.ISO8601FormatStyle().parse("2026-04-10T08:00:00Z")
    )
    let sameDayRevision = Targets(
        effectiveFromDay: "2026-04-10",
        minIntakesPerDay: 2,
        maxIntakesPerDay: 3,
        fastingPassHours: 13,
        fastingStretchHours: 15,
        weeklyHomeWorkouts: 4,
        weeklyBriskWalks: 3,
        portionRule: "One bowl, no seconds",
        createdAt: try Date.ISO8601FormatStyle().parse("2026-04-10T10:00:00Z")
    )

    try store.saveTargets(initial)
    try store.saveTargets(updated)
    try store.saveTargets(sameDayRevision)

    let april5 = try Date.ISO8601FormatStyle().parse("2026-04-05T12:00:00Z")
    let april10 = try Date.ISO8601FormatStyle().parse("2026-04-10T12:00:00Z")
    let april15 = try Date.ISO8601FormatStyle().parse("2026-04-15T12:00:00Z")

    let onApril5 = try store.targets(for: april5, calendar: calendar)
    #expect(onApril5.portionRule == "One normal plate, no seconds")
    #expect(onApril5.fastingPassHours == 12)
    #expect(onApril5.weeklyHomeWorkouts == 3)

    let onApril10 = try store.targets(for: april10, calendar: calendar)
    #expect(onApril10.portionRule == "One bowl, no seconds")
    #expect(onApril10.maxIntakesPerDay == 3)
    #expect(onApril10.fastingPassHours == 13)
    #expect(onApril10.weeklyBriskWalks == 3)

    let onApril15 = try store.targets(for: april15, calendar: calendar)
    #expect(onApril15.id == sameDayRevision.id)

    #expect(try store.allTargets().count == 3)
}
