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

@Test func manualTicksCanBeAddedAndRemovedForADayAndAreIdempotent() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let calendar = utcCalendar()

    let monday = try Date.ISO8601FormatStyle().parse("2026-04-20T10:00:00Z")
    let tick1 = try store.saveManualMovementTick(.homeWorkout, on: monday, calendar: calendar)
    let tick2 = try store.saveManualMovementTick(.homeWorkout, on: monday, calendar: calendar)
    let walkTick = try store.saveManualMovementTick(.briskWalk, on: monday, calendar: calendar)

    #expect(tick1.id == tick2.id)

    let week = WeeklyReviewWeek.containing(monday, calendar: calendar)
    let ticks = try store.movementTicks(in: week, calendar: calendar)
    #expect(ticks.count == 2)
    #expect(Set(ticks.map(\.kind)) == [.homeWorkout, .briskWalk])

    // Deleting a Health workout batch never deletes manual ticks.
    try store.applyAppleHealthBatch(
        .workouts([]),
        deleting: [tick1.id, walkTick.id],
        checkpoint: AppleHealthCheckpoint(startDate: monday, anchorData: Data([1]))
    )
    #expect(try store.movementTicks(in: week, calendar: calendar).count == 2)

    try store.deleteManualMovementTick(.homeWorkout, on: monday, calendar: calendar)
    let remaining = try store.movementTicks(in: week, calendar: calendar)
    #expect(remaining.map(\.kind) == [.briskWalk])
}

@Test func manualTickAndHealthWorkoutOfSameKindOnSameDayCountOnce() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let calendar = utcCalendar()

    let monday = try Date.ISO8601FormatStyle().parse("2026-04-20T09:00:00Z")
    let tuesday = try Date.ISO8601FormatStyle().parse("2026-04-21T09:00:00Z")
    let wednesdayMorning = try Date.ISO8601FormatStyle().parse("2026-04-22T07:00:00Z")
    let wednesdayEvening = try Date.ISO8601FormatStyle().parse("2026-04-22T18:00:00Z")

    let mondayHealthHomeID = UUID()
    let wedHealthHome1 = UUID()
    let wedHealthHome2 = UUID()

    try store.applyAppleHealthBatch(
        .workouts([
            AppleHealthWorkoutSample(
                id: mondayHealthHomeID,
                startedAt: monday,
                durationSeconds: 20 * 60,
                activityType: .yoga
            ),
            AppleHealthWorkoutSample(
                id: wedHealthHome1,
                startedAt: wednesdayMorning,
                durationSeconds: 15 * 60,
                activityType: .highIntensityIntervalTraining
            ),
            AppleHealthWorkoutSample(
                id: wedHealthHome2,
                startedAt: wednesdayEvening,
                durationSeconds: 25 * 60,
                activityType: .traditionalStrengthTraining
            ),
        ]),
        deleting: [],
        checkpoint: AppleHealthCheckpoint(startDate: monday, anchorData: Data([1]))
    )

    // Same kind on same day as Health workout -> deduplicated (still 1 on Monday).
    try store.saveManualMovementTick(.homeWorkout, on: monday, calendar: calendar)
    // Different kind on same day -> counts separately.
    try store.saveManualMovementTick(.briskWalk, on: monday, calendar: calendar)
    // Same kind on a different day -> counts separately.
    try store.saveManualMovementTick(.homeWorkout, on: tuesday, calendar: calendar)
    // Manual tick on a day with 2 Health workouts -> still 2 on Wednesday.
    try store.saveManualMovementTick(.homeWorkout, on: wednesdayMorning, calendar: calendar)

    let tally = try store.weeklyMovementTally(containing: monday, calendar: calendar)
    #expect(tally.homeWorkouts == 4) // Mon (1) + Tue (1) + Wed (2)
    #expect(tally.briskWalks == 1)   // Mon (1)
    #expect(tally.hasManualTick(.homeWorkout, onDayKey: "2026-04-20"))
    #expect(tally.hasHealthWorkout(.homeWorkout, onDayKey: "2026-04-20", calendar: calendar))

    // Removing Monday's manual tick keeps Monday's Health workout counted.
    try store.deleteManualMovementTick(.homeWorkout, on: monday, calendar: calendar)
    let afterManualRemoved = try store.weeklyMovementTally(containing: monday, calendar: calendar)
    #expect(afterManualRemoved.homeWorkouts == 4)

    // Removing Monday's Health workout drops the count by 1.
    try store.applyAppleHealthBatch(
        .workouts([]),
        deleting: [mondayHealthHomeID],
        checkpoint: AppleHealthCheckpoint(startDate: monday, anchorData: Data([2]))
    )
    let afterHealthRemoved = try store.weeklyMovementTally(containing: monday, calendar: calendar)
    #expect(afterHealthRemoved.homeWorkouts == 3)
}

@Test func weeklyMovementTallyRespectsMondayToSundayWeekBoundary() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let calendar = utcCalendar()

    // 2026-04-20 is Monday; 2026-04-26 is Sunday.
    let prevSundayEnd = try Date.ISO8601FormatStyle().parse("2026-04-19T23:59:59Z")
    let mondayStart = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
    let sundayEnd = try Date.ISO8601FormatStyle().parse("2026-04-26T23:59:59Z")
    let nextMondayStart = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")

    try store.applyAppleHealthBatch(
        .workouts([
            AppleHealthWorkoutSample(startedAt: prevSundayEnd, durationSeconds: 20 * 60, activityType: .coreTraining),
            AppleHealthWorkoutSample(startedAt: mondayStart, durationSeconds: 20 * 60, activityType: .pilates),
            AppleHealthWorkoutSample(startedAt: sundayEnd, durationSeconds: 30 * 60, activityType: .walking),
            AppleHealthWorkoutSample(startedAt: nextMondayStart, durationSeconds: 20 * 60, activityType: .functionalStrengthTraining),
        ]),
        deleting: [],
        checkpoint: AppleHealthCheckpoint(startDate: prevSundayEnd, anchorData: Data([1]))
    )
    try store.saveManualMovementTick(.briskWalk, on: prevSundayEnd, calendar: calendar)
    try store.saveManualMovementTick(.briskWalk, on: nextMondayStart, calendar: calendar)

    let mondayTally = try store.weeklyMovementTally(containing: mondayStart, calendar: calendar)
    let sundayTally = try store.weeklyMovementTally(containing: sundayEnd, calendar: calendar)
    #expect(mondayTally == sundayTally)
    #expect(mondayTally.week.key == "2026-04-20")
    #expect(mondayTally.homeWorkouts == 1)
    #expect(mondayTally.briskWalks == 1)

    let prevWeekTally = try store.weeklyMovementTally(containing: prevSundayEnd, calendar: calendar)
    #expect(prevWeekTally.week.key == "2026-04-13")
    #expect(prevWeekTally.homeWorkouts == 1)
    #expect(prevWeekTally.briskWalks == 1)

    let nextWeekTally = try store.weeklyMovementTally(containing: nextMondayStart, calendar: calendar)
    #expect(nextWeekTally.week.key == "2026-04-27")
    #expect(nextWeekTally.homeWorkouts == 1)
    #expect(nextWeekTally.briskWalks == 1)
}

@Test func weeklyMovementTallyUsesTargetsInEffectForThatWeek() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let calendar = utcCalendar()

    let previousWeekDay = try Date.ISO8601FormatStyle().parse("2026-04-15T12:00:00Z")
    let currentWeekDay = try Date.ISO8601FormatStyle().parse("2026-04-22T12:00:00Z")

    try store.saveTargets(Targets(
        effectiveFromDay: "2026-04-22",
        weeklyHomeWorkouts: 4,
        weeklyBriskWalks: 3
    ))

    let previousTally = try store.weeklyMovementTally(containing: previousWeekDay, calendar: calendar)
    #expect(previousTally.homeWorkoutTarget == Targets.defaultWeeklyHomeWorkouts)
    #expect(previousTally.briskWalkTarget == Targets.defaultWeeklyBriskWalks)

    let currentTally = try store.weeklyMovementTally(containing: currentWeekDay, calendar: calendar)
    #expect(currentTally.homeWorkoutTarget == 4)
    #expect(currentTally.briskWalkTarget == 3)
}

@Test func manualTicksAloneComputeWeeklyTallyWithoutHealthAccess() throws {
    let (store, directory) = try makeStore()
    defer { try? FileManager.default.removeItem(at: directory) }
    let calendar = utcCalendar()

    let mon = try Date.ISO8601FormatStyle().parse("2026-04-20T12:00:00Z")
    let tue = try Date.ISO8601FormatStyle().parse("2026-04-21T12:00:00Z")
    let wed = try Date.ISO8601FormatStyle().parse("2026-04-22T12:00:00Z")
    let thu = try Date.ISO8601FormatStyle().parse("2026-04-23T12:00:00Z")
    let fri = try Date.ISO8601FormatStyle().parse("2026-04-24T12:00:00Z")

    try store.saveManualMovementTick(.homeWorkout, on: mon, calendar: calendar)
    try store.saveManualMovementTick(.homeWorkout, on: wed, calendar: calendar)
    try store.saveManualMovementTick(.homeWorkout, on: fri, calendar: calendar)
    try store.saveManualMovementTick(.briskWalk, on: tue, calendar: calendar)
    try store.saveManualMovementTick(.briskWalk, on: thu, calendar: calendar)

    let tally = try store.weeklyMovementTally(containing: fri, calendar: calendar)
    #expect(tally.homeWorkouts == 3)
    #expect(tally.briskWalks == 2)
    #expect(tally.homeWorkoutTarget == 3)
    #expect(tally.briskWalkTarget == 2)
    #expect(tally.healthWorkouts.isEmpty)
}
