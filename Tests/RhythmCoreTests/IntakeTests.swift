import Foundation
import RhythmCore
import Testing

@Test func intakeSavesUpdatesAndDeletesThroughHealthStore() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let occurredAt = try Date.ISO8601FormatStyle().parse("2026-04-04T18:00:00Z")
    let interval = DateInterval(start: occurredAt.addingTimeInterval(-60), duration: 120)

    var intake = Intake(occurredAt: occurredAt, portionRating: .asPlanned, note: "Dal")
    try store.saveIntake(intake)
    let fetched = try #require(try store.intake(id: intake.id))
    #expect(fetched.occurredAt == occurredAt)
    #expect(fetched.portionRating == .asPlanned)
    #expect(fetched.note == "Dal")
    #expect(try store.intakes(in: interval).map(\.id) == [intake.id])

    let noteFree = Intake(occurredAt: occurredAt.addingTimeInterval(30), portionRating: .smaller)
    try store.saveIntake(noteFree)
    let fetchedNoteFree = try #require(try store.intake(id: noteFree.id))
    #expect(fetchedNoteFree.portionRating == .smaller)
    #expect(fetchedNoteFree.note == nil)

    intake.portionRating = .larger
    intake.note = "Dal and rice"
    try store.saveIntake(intake)
    let updated = try #require(try store.intake(id: intake.id))
    #expect(updated.portionRating == .larger)
    #expect(updated.note == "Dal and rice")

    try store.deleteIntake(id: intake.id)
    #expect(try store.intake(id: intake.id) == nil)
    #expect(try store.intakes(in: interval).map(\.id) == [noteFree.id])
}

@Test func currentFastMeasuresElapsedHoursAcrossMidnight() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))

    let dinner = try Date.ISO8601FormatStyle().parse("2026-04-09T19:00:00Z")
    let morning = try Date.ISO8601FormatStyle().parse("2026-04-10T08:30:00Z")
    let breakfast = try Date.ISO8601FormatStyle().parse("2026-04-10T10:00:00Z")
    let noon = try Date.ISO8601FormatStyle().parse("2026-04-10T12:00:00Z")

    #expect(try store.currentFast(asOf: morning) == nil)

    try store.saveIntake(Intake(occurredAt: dinner, portionRating: .asPlanned))
    try store.saveIntake(Intake(occurredAt: breakfast, portionRating: .smaller))

    let overnight = try #require(try store.currentFast(asOf: morning))
    #expect(overnight.startedAt == dinner)
    #expect(overnight.hours == 13.5)

    let midday = try #require(try store.currentFast(asOf: noon))
    #expect(midday.startedAt == breakfast)
    #expect(midday.hours == 2.0)
}
