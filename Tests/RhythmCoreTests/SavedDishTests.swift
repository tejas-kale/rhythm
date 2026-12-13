import Foundation
import RhythmCore
import Testing

@Test func savedDishPrefillsARepeatAndLearnsUpdatedSignals() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "journal.sqlite"))
    var dal = Intake(kind: .meal, label: "Dal", wholeFood: true, plantSpecies: ["masoor", "jeera"])
    try store.saveIntake(dal, rememberDish: true)

    let original = try #require(try store.savedDish(matching: "  dAL "))
    let repeatIntake = original.intake(at: dal.occurredAt.addingTimeInterval(3600))
    #expect(repeatIntake.id != dal.id)
    #expect(repeatIntake.wholeFood == true)
    #expect(repeatIntake.plantSpecies == ["masoor", "jeera"])
    #expect(try store.savedDish(matching: "Dal with extra rice") == nil)

    dal.plantSpecies.append("tamarind")
    try store.saveIntake(dal, rememberDish: true)
    #expect(try store.recentSavedDishes(limit: 3).map(\.id) == [original.id])
    #expect(try store.savedDish(matching: "Dal")?.plantSpecies == dal.plantSpecies)
}
