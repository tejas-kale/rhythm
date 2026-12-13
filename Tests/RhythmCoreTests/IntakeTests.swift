import Foundation
import RhythmCore
import Testing

@Test func intakeSlipsOnlyApplyToActiveHabits() {
    let snack = Intake(kind: .snack, wholeFood: false)
    #expect(snack.slipHabits(activePhase: 1) == [])
    #expect(snack.slipHabits(activePhase: 2) == [.overnightFast])
    #expect(snack.slipHabits(activePhase: 3) == [.overnightFast, .wholeFoods])

    let beverage = Intake(kind: .beverage, liquidSugar: true)
    #expect(beverage.slipHabits(activePhase: 1) == [.liquidSugar])

    let plainTea = Intake(kind: .beverage, breaksFast: false)
    #expect(plainTea.slipHabits(activePhase: 5).isEmpty)
    #expect(Intake(kind: .meal, wholeFood: true).slipHabits(activePhase: 3).isEmpty)
}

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
