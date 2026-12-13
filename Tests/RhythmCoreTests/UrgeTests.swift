import Foundation
import RhythmCore
import Testing

@Test func urgeSavesUpdatesAndDeletesWithoutLinkedIntake() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let occurredAt = try Date.ISO8601FormatStyle().parse("2026-04-12T15:30:00Z")
    let interval = DateInterval(start: occurredAt.addingTimeInterval(-60), duration: 120)

    var urge = Urge(
        occurredAt: occurredAt,
        cravedFood: "Chocolate",
        intensity: 4,
        trigger: .stressed,
        outcome: .rodeItOut
    )
    try store.saveUrge(urge)

    let fetched = try #require(try store.urge(id: urge.id))
    #expect(fetched.occurredAt == occurredAt)
    #expect(fetched.cravedFood == "Chocolate")
    #expect(fetched.intensity == 4)
    #expect(fetched.trigger == .stressed)
    #expect(fetched.outcome == .rodeItOut)
    #expect(fetched.linkedIntakeID == nil)
    #expect(try store.urges(in: interval).map(\.id) == [urge.id])

    urge.cravedFood = "Dark chocolate"
    urge.intensity = 2
    urge.trigger = .sawFood
    urge.outcome = .swappedIt
    try store.saveUrge(urge)

    let updated = try #require(try store.urge(id: urge.id))
    #expect(updated.cravedFood == "Dark chocolate")
    #expect(updated.intensity == 2)
    #expect(updated.trigger == .sawFood)
    #expect(updated.outcome == .swappedIt)

    try store.deleteUrge(id: urge.id)
    #expect(try store.urge(id: urge.id) == nil)
    #expect(try store.urges(in: interval).isEmpty)
}

@Test func urgeSavesWithLinkedIntakeAndDeletingUrgeKeepsIntake() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let occurredAt = try Date.ISO8601FormatStyle().parse("2026-04-12T20:15:00Z")
    let interval = DateInterval(start: occurredAt.addingTimeInterval(-60), duration: 120)

    let urge = Urge(
        occurredAt: occurredAt,
        cravedFood: "Crisps",
        intensity: 5,
        trigger: .bored,
        outcome: .ateSomething
    )
    let linkedIntake = Intake(occurredAt: occurredAt, portionRating: .larger)

    let savedUrge = try store.saveUrge(urge, linkedIntake: linkedIntake)
    #expect(savedUrge.linkedIntakeID == linkedIntake.id)

    let fetchedUrge = try #require(try store.urge(id: urge.id))
    #expect(fetchedUrge.linkedIntakeID == linkedIntake.id)
    #expect(fetchedUrge.outcome == .ateSomething)

    let fetchedIntake = try #require(try store.intake(id: linkedIntake.id))
    #expect(fetchedIntake.occurredAt == occurredAt)
    #expect(fetchedIntake.portionRating == .larger)
    #expect(try store.intakes(in: interval).map(\.id) == [linkedIntake.id])

    try store.deleteUrge(id: urge.id)
    #expect(try store.urge(id: urge.id) == nil)

    let survivingIntake = try #require(try store.intake(id: linkedIntake.id))
    #expect(survivingIntake.id == linkedIntake.id)
    #expect(survivingIntake.portionRating == .larger)
    #expect(try store.intakes(in: interval).map(\.id) == [linkedIntake.id])
}

@Test func urgeClampsIntensityAndUsesSpecRawValues() {
    let low = Urge(cravedFood: "Biscuits", intensity: 0, trigger: .tired, outcome: .rodeItOut)
    let high = Urge(cravedFood: "Cake", intensity: 9, trigger: .social, outcome: .ateSomething)
    #expect(low.intensity == 1)
    #expect(high.intensity == 5)

    #expect(UrgeTrigger.allCases.map(\.rawValue) == [
        "bored",
        "stressed",
        "tired",
        "hungry",
        "social",
        "saw food",
    ])
    #expect(UrgeOutcome.allCases.map(\.rawValue) == [
        "rode it out",
        "ate something",
        "swapped it",
    ])
}
