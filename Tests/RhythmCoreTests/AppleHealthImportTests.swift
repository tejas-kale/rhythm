import Foundation
import RhythmCore
import Testing

@Test func replayingAHealthKitWorkoutKeepsOneRecordAndDeletionPreservesManualRecords() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let now = Date()
    let importedID = UUID()
    let imported = Movement(
        id: importedID, timestamp: now, activity: "Walking", durationSeconds: 2_000,
        source: .healthkit, hkUUID: importedID
    )
    let manual = Movement(timestamp: now.addingTimeInterval(3_600), activity: "Strength")
    let first = AppleHealthCheckpoint(startDate: now, anchorData: Data([1]))
    let second = AppleHealthCheckpoint(startDate: first.startDate, anchorData: Data([2]))

    try store.saveMovement(manual)
    try store.applyAppleHealthBatch(.workouts([imported]), deleting: [], checkpoint: first)
    try store.applyAppleHealthBatch(.workouts([imported]), deleting: [], checkpoint: first)
    #expect(try store.movements().count == 2)

    try store.applyAppleHealthBatch(.workouts([]), deleting: [importedID, manual.id], checkpoint: second)
    #expect(try store.movements().map(\.id) == [manual.id])
    #expect(try store.appleHealthCheckpoint(for: .workout)?.anchorData == second.anchorData)
}

@Test func aFailedHealthKitBatchCanRetryFromTheLastSuccessfulAnchor() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let id = UUID()
    let good = Movement(id: id, timestamp: .now, activity: "Walking", source: .healthkit, hkUUID: id)
    let invalid = Movement(timestamp: .now, activity: "Walking")
    let initial = AppleHealthCheckpoint(startDate: .now, anchorData: Data([1]))
    let next = AppleHealthCheckpoint(startDate: initial.startDate, anchorData: Data([2]))
    try store.applyAppleHealthBatch(.workouts([]), deleting: [], checkpoint: initial)

    #expect(throws: (any Error).self) {
        try store.applyAppleHealthBatch(.workouts([good, invalid]), deleting: [], checkpoint: next)
    }
    #expect(try store.movements().isEmpty)
    #expect(try store.appleHealthCheckpoint(for: .workout)?.anchorData == initial.anchorData)

    try store.applyAppleHealthBatch(.workouts([good]), deleting: [], checkpoint: next)
    #expect(try store.movements().map(\.id) == [good.id])
    #expect(try store.appleHealthCheckpoint(for: .workout)?.anchorData == next.anchorData)
}

@Test func overlappingWorkoutsKeepHealthKitMetricsAndTheManualNote() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let date = Date()
    let sampleID = UUID()
    let matched = Movement(timestamp: date.addingTimeInterval(-30 * 60), activity: "Walking", note: "Park")
    let separate = Movement(timestamp: date.addingTimeInterval(31 * 60), activity: "Cycling")
    try store.saveMovement(matched)
    try store.saveMovement(separate)
    let imported = Movement(
        id: sampleID, timestamp: date, activity: "Hiking", durationSeconds: 3000,
        distanceMeters: 5000, source: .healthkit, hkUUID: sampleID
    )
    let anchor = AppleHealthCheckpoint(startDate: date, anchorData: Data([1]))
    try store.applyAppleHealthBatch(.workouts([imported]), deleting: [], checkpoint: anchor)

    let visible = try store.movements()
    #expect(visible.map(\.id) == [separate.id, sampleID])
    let merged = try #require(visible.last)
    #expect(merged.note == "Park")
    #expect(merged.activity == "Hiking")
    #expect(merged.durationSeconds == 3000)
    #expect(merged.distanceMeters == 5000)

    try store.applyAppleHealthBatch(.workouts([]), deleting: [sampleID], checkpoint: anchor)
    #expect(try store.movements().map(\.id) == [separate.id, matched.id])
}
