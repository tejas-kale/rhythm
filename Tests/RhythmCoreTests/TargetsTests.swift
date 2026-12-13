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

@Test func updatingTargetsAddsEffectiveFromRecordAndPreservesHistory() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let calendar = utcCalendar()

    let april1 = try Date.ISO8601FormatStyle().parse("2026-04-01T08:00:00Z")
    let april10Morning = try Date.ISO8601FormatStyle().parse("2026-04-10T09:00:00Z")
    let april10Evening = try Date.ISO8601FormatStyle().parse("2026-04-10T18:00:00Z")

    let first = try store.updateTargets(
        minIntakesPerDay: 2,
        maxIntakesPerDay: 3,
        fastingPassHours: 12,
        fastingStretchHours: 14,
        weeklyHomeWorkouts: 3,
        weeklyBriskWalks: 2,
        portionRule: "  One normal plate  ",
        effectiveFrom: april1,
        calendar: calendar,
        createdAt: april1
    )
    let second = try store.updateTargets(
        minIntakesPerDay: 1,
        maxIntakesPerDay: 2,
        fastingPassHours: 13,
        fastingStretchHours: 15,
        weeklyHomeWorkouts: 4,
        weeklyBriskWalks: 3,
        portionRule: "One bowl\n",
        effectiveFrom: april10Morning,
        calendar: calendar,
        createdAt: april10Morning
    )
    let third = try store.updateTargets(
        minIntakesPerDay: 2,
        maxIntakesPerDay: 2,
        fastingPassHours: 14,
        fastingStretchHours: 16,
        weeklyHomeWorkouts: 5,
        weeklyBriskWalks: 2,
        portionRule: "One small bowl",
        effectiveFrom: april10Evening,
        calendar: calendar,
        createdAt: april10Evening
    )

    #expect(first.id != second.id)
    #expect(second.id != third.id)
    #expect(first.effectiveFromDay == "2026-04-01")
    #expect(first.portionRule == "One normal plate")
    #expect(second.effectiveFromDay == "2026-04-10")
    #expect(second.portionRule == "One bowl")
    #expect(third.effectiveFromDay == "2026-04-10")

    let history = try store.allTargets()
    #expect(history.count == 3)
    #expect(history.map(\.id) == [first.id, second.id, third.id])

    let onApril5 = try store.targets(for: try Date.ISO8601FormatStyle().parse("2026-04-05T12:00:00Z"), calendar: calendar)
    #expect(onApril5.id == first.id)

    let onApril10 = try store.targets(for: april10Morning, calendar: calendar)
    #expect(onApril10.id == third.id)
    #expect(onApril10.fastingPassHours == 14)
}

@Test func midWeekTargetChangePreservesPastDayChecksAndPastWeekMovementAndAppliesForward() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let calendar = utcCalendar()

    // Week 1 (past): Mon 2026-04-13 .. Sun 2026-04-19
    // Week 2 (current): Mon 2026-04-20 .. Sun 2026-04-26 (target change on Thu 2026-04-23)
    // Week 3 (future): Mon 2026-04-27 .. Sun 2026-05-03
    let initialDay = try Date.ISO8601FormatStyle().parse("2026-04-01T08:00:00Z")
    let pastWeekWed = try Date.ISO8601FormatStyle().parse("2026-04-15T12:00:00Z")
    let monday = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
    let tuesday = try Date.ISO8601FormatStyle().parse("2026-04-21T00:00:00Z")
    let wednesday = try Date.ISO8601FormatStyle().parse("2026-04-22T00:00:00Z")
    let thursday = try Date.ISO8601FormatStyle().parse("2026-04-23T00:00:00Z")
    let friday = try Date.ISO8601FormatStyle().parse("2026-04-24T00:00:00Z")
    let nextMonday = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")
    let nextTuesday = try Date.ISO8601FormatStyle().parse("2026-04-28T00:00:00Z")

    let initial = try store.updateTargets(
        minIntakesPerDay: 2,
        maxIntakesPerDay: 3,
        fastingPassHours: 12,
        fastingStretchHours: 14,
        weeklyHomeWorkouts: 3,
        weeklyBriskWalks: 2,
        portionRule: "One normal plate",
        effectiveFrom: initialDay,
        calendar: calendar,
        createdAt: initialDay
    )

    // Mid-week change on Thursday 2026-04-23
    let updated = try store.updateTargets(
        minIntakesPerDay: 1,
        maxIntakesPerDay: 2,
        fastingPassHours: 14,
        fastingStretchHours: 16,
        weeklyHomeWorkouts: 4,
        weeklyBriskWalks: 3,
        portionRule: "One small bowl",
        effectiveFrom: thursday,
        calendar: calendar,
        createdAt: thursday
    )

    // Tuesday (before change): 14h overnight fast (Mon 19:00 -> Tue 09:00) and 3 intakes
    // Under old targets (2-3 intakes, 12h pass / 14h stretch): pass, pass, stretch reached.
    try store.saveIntake(Intake(occurredAt: monday.addingTimeInterval(19 * 3_600)))
    try store.saveIntake(Intake(occurredAt: tuesday.addingTimeInterval(9 * 3_600)))
    try store.saveIntake(Intake(occurredAt: tuesday.addingTimeInterval(13 * 3_600)))
    try store.saveIntake(Intake(occurredAt: tuesday.addingTimeInterval(19 * 3_600)))

    // Thursday (day of change): 13h overnight fast (Wed 20:00 -> Thu 09:00) and 3 intakes
    // Under new targets (1-2 intakes, 14h pass / 16h stretch): over, fail, stretch not reached.
    try store.saveIntake(Intake(occurredAt: wednesday.addingTimeInterval(20 * 3_600)))
    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(9 * 3_600)))
    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(13 * 3_600)))
    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(19 * 3_600)))

    // Friday (after change): 14h overnight fast (Thu 19:00 -> Fri 09:00) and 2 intakes
    // Under new targets (1-2 intakes, 14h pass / 16h stretch): pass, pass, stretch NOT reached.
    try store.saveIntake(Intake(occurredAt: friday.addingTimeInterval(9 * 3_600)))
    try store.saveIntake(Intake(occurredAt: friday.addingTimeInterval(18 * 3_600)))

    // Next Monday (future week): 1 intake -> pass under new min=1 target (would have been .under under old min=2).
    try store.saveIntake(Intake(occurredAt: nextMonday.addingTimeInterval(12 * 3_600)))

    let weekChecks = try store.dayChecks(
        in: DateInterval(start: monday, end: nextTuesday),
        asOf: nextTuesday,
        calendar: calendar
    )
    let checksByDay = Dictionary(uniqueKeysWithValues: weekChecks.map { (calendar.civilDayKey(for: $0.day), $0) })

    let tueChecks = try #require(checksByDay["2026-04-21"])
    #expect(tueChecks.targets.id == initial.id)
    #expect(tueChecks.targets.portionRule == "One normal plate")
    #expect(tueChecks.intakeCheck == .pass)
    #expect(tueChecks.fastingCheck == .pass)
    #expect(tueChecks.reachedFastingStretch)

    let thuChecks = try #require(checksByDay["2026-04-23"])
    #expect(thuChecks.targets.id == updated.id)
    #expect(thuChecks.targets.portionRule == "One small bowl")
    #expect(thuChecks.intakeCheck == .over)
    #expect(thuChecks.fastingCheck == .fail)
    #expect(!thuChecks.reachedFastingStretch)

    let friChecks = try #require(checksByDay["2026-04-24"])
    #expect(friChecks.targets.id == updated.id)
    #expect(friChecks.intakeCheck == .pass)
    #expect(friChecks.fastingCheck == .pass)
    #expect(!friChecks.reachedFastingStretch)

    let nextMonChecks = try #require(checksByDay["2026-04-27"])
    #expect(nextMonChecks.targets.id == updated.id)
    #expect(nextMonChecks.intakeCheck == .pass)

    // Movement tallies: past week keeps old targets; current and future weeks use new targets.
    let pastWeekTally = try store.weeklyMovementTally(containing: pastWeekWed, calendar: calendar)
    #expect(pastWeekTally.homeWorkoutTarget == 3)
    #expect(pastWeekTally.briskWalkTarget == 2)

    let currentWeekTally = try store.weeklyMovementTally(containing: tuesday, calendar: calendar)
    #expect(currentWeekTally.homeWorkoutTarget == 4)
    #expect(currentWeekTally.briskWalkTarget == 3)

    let futureWeekTally = try store.weeklyMovementTally(containing: nextMonday, calendar: calendar)
    #expect(futureWeekTally.homeWorkoutTarget == 4)
    #expect(futureWeekTally.briskWalkTarget == 3)

    #expect(try store.allTargets().count == 2)
}

@Test func targetUpdateEmitsLiveDayChecksAndMovementTallyUpdates() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HealthStore(databaseURL: directory.appending(path: "rhythm.sqlite"))
    let calendar = utcCalendar()

    let thursday = try Date.ISO8601FormatStyle().parse("2026-04-23T00:00:00Z")
    let dayInterval = try #require(calendar.dateInterval(of: .day, for: thursday))
    let asOf = thursday.addingTimeInterval(20 * 3_600)

    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(9 * 3_600)))
    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(13 * 3_600)))
    try store.saveIntake(Intake(occurredAt: thursday.addingTimeInterval(19 * 3_600)))

    var checksIterator = store.dayChecksUpdates(in: dayInterval, asOf: asOf, calendar: calendar).makeAsyncIterator()
    var tallyIterator = store.weeklyMovementTallyUpdates(containing: thursday, calendar: calendar).makeAsyncIterator()

    let initialChecks = try #require(try await checksIterator.next()?.first)
    let initialTally = try #require(try await tallyIterator.next())
    #expect(initialChecks.intakeCheck == .pass)
    #expect(initialTally.homeWorkoutTarget == 3)
    #expect(initialTally.briskWalkTarget == 2)

    try store.updateTargets(
        minIntakesPerDay: 1,
        maxIntakesPerDay: 2,
        fastingPassHours: 14,
        fastingStretchHours: 16,
        weeklyHomeWorkouts: 5,
        weeklyBriskWalks: 4,
        portionRule: "One bowl",
        effectiveFrom: thursday,
        calendar: calendar,
        createdAt: asOf
    )

    var latestChecks = initialChecks
    while latestChecks.targets.maxIntakesPerDay != 2 {
        latestChecks = try #require(try await checksIterator.next()?.first)
    }
    #expect(latestChecks.intakeCheck == .over)

    var latestTally = initialTally
    while latestTally.homeWorkoutTarget != 5 {
        latestTally = try #require(try await tallyIterator.next())
    }
    #expect(latestTally.briskWalkTarget == 4)
}
