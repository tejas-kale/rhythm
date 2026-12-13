import Foundation
import RhythmCore
import Testing

private func utcCalendar() -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
}

private func makeStore() throws -> (store: HealthStore, directory: URL) {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    return (store, directory)
}

@Test func healthWorkoutsClassifyHomeWorkoutsAndBriskWalksByTypeAndMinimumLength() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let base = try Date.ISO8601FormatStyle().parse("2026-04-20T08:00:00Z")
    let qualifyingHomeTypes: [AppleHealthWorkoutType] = [
        .traditionalStrengthTraining,
        .functionalStrengthTraining,
        .highIntensityIntervalTraining,
        .coreTraining,
        .yoga,
        .pilates,
    ]

    var samples: [AppleHealthWorkoutSample] = []
    var expectedHomeIDs: Set<UUID> = []
    for (offset, workoutType) in qualifyingHomeTypes.enumerated() {
        let validID = UUID()
        expectedHomeIDs.insert(validID)
        samples.append(AppleHealthWorkoutSample(
            id: validID,
            startedAt: base.addingTimeInterval(TimeInterval(offset * 3_600)),
            durationSeconds: 15 * 60,
            activityType: workoutType
        ))
        // One second below the 15-minute threshold must not be imported.
        samples.append(AppleHealthWorkoutSample(
            id: UUID(),
            startedAt: base.addingTimeInterval(TimeInterval(offset * 3_600 + 1_800)),
            durationSeconds: 15 * 60 - 1,
            activityType: workoutType
        ))
    }

    let validWalkID = UUID()
    samples.append(AppleHealthWorkoutSample(
        id: validWalkID,
        startedAt: base.addingTimeInterval(10 * 3_600),
        durationSeconds: 30 * 60,
        activityType: .walking
    ))
    // One second below the 30-minute threshold must not be imported.
    samples.append(AppleHealthWorkoutSample(
        id: UUID(),
        startedAt: base.addingTimeInterval(11 * 3_600),
        durationSeconds: 30 * 60 - 1,
        activityType: .walking
    ))
    // Other workout types (e.g. running, cycling) must not be imported regardless of length.
    samples.append(AppleHealthWorkoutSample(
        id: UUID(),
        startedAt: base.addingTimeInterval(12 * 3_600),
        durationSeconds: 60 * 60,
        activityType: .other
    ))

    let checkpoint = AppleHealthCheckpoint(startDate: base, anchorData: Data([1]))
    try store.applyAppleHealthBatch(.workouts(samples), deleting: [], checkpoint: checkpoint)

    let imported = try store.movements()
    #expect(imported.count == qualifyingHomeTypes.count + 1)

    let importedHomeIDs = Set(imported.filter { $0.kind == .homeWorkout }.map(\.id))
    let importedWalkIDs = Set(imported.filter { $0.kind == .briskWalk }.map(\.id))
    #expect(importedHomeIDs == expectedHomeIDs)
    #expect(importedWalkIDs == [validWalkID])
}

@Test func replayingAHealthKitWorkoutKeepsOneRecordAndDeletionRemovesIt() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-20T09:00:00Z")
    let importedID = UUID()
    let sample = AppleHealthWorkoutSample(
        id: importedID,
        startedAt: now,
        durationSeconds: 35 * 60,
        activityType: .walking
    )
    let first = AppleHealthCheckpoint(startDate: now, anchorData: Data([1]))
    let second = AppleHealthCheckpoint(startDate: first.startDate, anchorData: Data([2]))

    try store.applyAppleHealthBatch(.workouts([sample]), deleting: [], checkpoint: first)
    try store.applyAppleHealthBatch(.workouts([sample]), deleting: [], checkpoint: first)
    #expect(try store.movements().map(\.id) == [importedID])

    try store.applyAppleHealthBatch(.workouts([]), deleting: [importedID], checkpoint: second)
    #expect(try store.movements().isEmpty)
    #expect(try store.appleHealthCheckpoint(for: .workout)?.anchorData == second.anchorData)
}

@Test func aFailedHealthKitBatchRollsBackToTheLastSuccessfulAnchor() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }

    let now = try Date.ISO8601FormatStyle().parse("2026-04-20T09:00:00Z")
    let good = AppleHealthWorkoutSample(
        id: UUID(),
        startedAt: now,
        durationSeconds: 35 * 60,
        activityType: .walking
    )
    let invalid = AppleHealthWorkoutSample(
        id: UUID(),
        startedAt: now,
        durationSeconds: -1,
        activityType: .walking
    )
    let initial = AppleHealthCheckpoint(startDate: now, anchorData: Data([1]))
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
