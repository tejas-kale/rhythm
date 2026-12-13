import Foundation
import GRDB
import RhythmCore
import Testing

@Test func manualIntakeSavesUpdatesAndDeletesThroughHealthStore() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let occurredAt = try Date.ISO8601FormatStyle().parse("2026-04-04T18:00:00Z")
    let interval = DateInterval(start: occurredAt.addingTimeInterval(-60), duration: 120)

    var intake = Intake(kind: .meal, occurredAt: occurredAt, label: "Dal", wholeFood: true)
    try store.saveIntake(intake)
    #expect(try store.intake(id: intake.id)?.label == "Dal")
    #expect(try store.intakes(in: interval).map(\.id) == [intake.id])

    intake.kind = .snack
    intake.label = "Dal and rice"
    try store.saveIntake(intake)
    let updated = try #require(try store.intake(id: intake.id))
    #expect(updated.kind == .snack)
    #expect(updated.label == "Dal and rice")

    try store.deleteIntake(id: intake.id)
    #expect(try store.intake(id: intake.id) == nil)
    #expect(try store.intakes(in: interval).isEmpty)
}

@Test func legacyTablesStayIntactUntilMigrationDropsThem() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))

    let expectedTables: Set<String> = [
        "programs",
        "phaseTransitions",
        "bodyMeasurements",
        "movements",
        "metricSettings",
        "intakes",
        "plantSpeciesEdits",
        "dailyCheckIns",
        "stateOfMind",
        "appleHealthImportProgress",
        "weeklyReviews",
        "savedDishes",
        "dietaryProfiles",
    ]
    let actualTables = try store.database.read { db in
        try Set(String.fetchAll(db, sql: "SELECT name FROM sqlite_schema WHERE type = 'table'"))
    }
    #expect(expectedTables.isSubset(of: actualTables))
}
