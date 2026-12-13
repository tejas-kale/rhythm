import Foundation
import RhythmCore
import Testing

private func makeStore() throws -> (HealthStore, URL) {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    return (store, directory)
}

private var gmtCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}

@Test func eveningReminderFiresAt2100ByDefaultWhenDayHasNoIntake() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-10T18:00:00Z")
    let expectedToday = try Date.ISO8601FormatStyle().parse("2026-04-10T21:00:00Z")
    let expectedTomorrow = try Date.ISO8601FormatStyle().parse("2026-04-11T21:00:00Z")

    let reminders = try store.scheduledEveningReminders(after: now, calendar: gmtCalendar, days: 2)

    #expect(reminders.map(\.delivery) == [expectedToday, expectedTomorrow])

    let afterReminder = try Date.ISO8601FormatStyle().parse("2026-04-10T21:00:00Z")
    let upcoming = try store.scheduledEveningReminders(after: afterReminder, calendar: gmtCalendar, days: 2)
    #expect(upcoming.map(\.delivery) == [expectedTomorrow])
}

@Test func eveningReminderStaysSilentWhenDayHasIntakeAndRestoresOnDelete() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-10T18:00:00Z")
    let lunch = try Date.ISO8601FormatStyle().parse("2026-04-10T12:30:00Z")
    let expectedToday = try Date.ISO8601FormatStyle().parse("2026-04-10T21:00:00Z")
    let expectedTomorrow = try Date.ISO8601FormatStyle().parse("2026-04-11T21:00:00Z")

    let intake = Intake(occurredAt: lunch, portionRating: .asPlanned)
    try store.saveIntake(intake)

    let afterLogging = try store.scheduledEveningReminders(after: now, calendar: gmtCalendar, days: 2)
    #expect(afterLogging.map(\.delivery) == [expectedTomorrow])

    try store.deleteIntake(id: intake.id)
    let afterDeleting = try store.scheduledEveningReminders(after: now, calendar: gmtCalendar, days: 2)
    #expect(afterDeleting.map(\.delivery) == [expectedToday, expectedTomorrow])
}

@Test func eveningReminderStaysSilentWhenTurnedOff() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-10T18:00:00Z")
    let preferences = NudgePreferences(isEnabled: false)

    let reminders = try store.scheduledEveningReminders(
        after: now,
        preferences: preferences,
        calendar: gmtCalendar,
        days: 7
    )

    #expect(reminders.isEmpty)
}

@Test func eveningReminderRespectsCustomTime() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-10T18:00:00Z")
    let preferences = NudgePreferences(isEnabled: true, time: NudgeClockTime(hour: 19, minute: 30))
    let expectedToday = try Date.ISO8601FormatStyle().parse("2026-04-10T19:30:00Z")

    let reminders = try store.scheduledEveningReminders(
        after: now,
        preferences: preferences,
        calendar: gmtCalendar,
        days: 1
    )

    #expect(reminders.map(\.delivery) == [expectedToday])
}

@Test func nudgeJournalUpdatesEmitsWhenIntakeChanges() async throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let lunch = try Date.ISO8601FormatStyle().parse("2026-04-10T12:30:00Z")
    var iterator = store.nudgeJournalUpdates().makeAsyncIterator()

    // Initial observation emission.
    _ = try await iterator.next()
    #expect(try store.hasIntake(on: lunch, calendar: gmtCalendar) == false)

    try store.saveIntake(Intake(occurredAt: lunch, portionRating: .asPlanned))
    _ = try await iterator.next()
    #expect(try store.hasIntake(on: lunch, calendar: gmtCalendar) == true)
}
