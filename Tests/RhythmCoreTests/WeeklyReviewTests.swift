import Foundation
import RhythmCore
import Testing

private func withWeeklyReviewStore(
    _ body: (HealthStore, Calendar) throws -> Void
) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try HealthStore(databaseURL: folder.appending(path: "rhythm.sqlite"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    try body(store, calendar)
}

@Test func weeklyReviewComputesEveryNumberForHandBuiltWeek() throws {
    try withWeeklyReviewStore { store, calendar in
        // 2026-04-20 is Monday, 2026-04-26 is Sunday.
        let prevSun = try Date.ISO8601FormatStyle().parse("2026-04-19T00:00:00Z")
        let mon = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
        let tue = try Date.ISO8601FormatStyle().parse("2026-04-21T00:00:00Z")
        let wed = try Date.ISO8601FormatStyle().parse("2026-04-22T00:00:00Z")
        let thu = try Date.ISO8601FormatStyle().parse("2026-04-23T00:00:00Z")
        let fri = try Date.ISO8601FormatStyle().parse("2026-04-24T00:00:00Z")
        let sun = try Date.ISO8601FormatStyle().parse("2026-04-26T00:00:00Z")
        let nextMon = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")

        // Previous Sunday dinner sets up Monday's overnight fast (20:00 -> Mon 09:00 = 13h).
        try store.saveIntake(Intake(occurredAt: prevSun.addingTimeInterval(20 * 3_600), portionRating: .asPlanned))
        // Previous Sunday urge should be excluded from this week.
        try store.saveUrge(Urge(occurredAt: prevSun.addingTimeInterval(22 * 3_600), trigger: .hungry, outcome: .rodeItOut))

        // Monday: 3 intakes (pass), 13h fast (pass), portions ok (pass)
        try store.saveIntake(Intake(occurredAt: mon.addingTimeInterval(9 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: mon.addingTimeInterval(13 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: mon.addingTimeInterval(19 * 3_600), portionRating: .asPlanned))

        // Tuesday: 2 intakes (pass), 14.5h fast (pass + stretch), 1 larger (fail)
        try store.saveIntake(Intake(occurredAt: tue.addingTimeInterval(9.5 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: tue.addingTimeInterval(18.5 * 3_600), portionRating: .larger))

        // Wednesday: 4 intakes (over), 11.5h fast (fail), 1 larger (fail)
        try store.saveIntake(Intake(occurredAt: wed.addingTimeInterval(6 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: wed.addingTimeInterval(10 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: wed.addingTimeInterval(14 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: wed.addingTimeInterval(20 * 3_600), portionRating: .larger))

        // Thursday: 1 intake (under), 13h fast (pass), portions ok (pass)
        try store.saveIntake(Intake(occurredAt: thu.addingTimeInterval(9 * 3_600), portionRating: .asPlanned))

        // Friday: 2 intakes (pass), 24h fast -> capped at 18h (unlogged), portions ok (pass)
        try store.saveIntake(Intake(occurredAt: fri.addingTimeInterval(9 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: fri.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))

        // Saturday: unlogged (0 intakes)

        // Sunday: 2 intakes (pass), no Saturday intake -> no fast (unlogged), portions ok (pass)
        try store.saveIntake(Intake(occurredAt: sun.addingTimeInterval(10 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: sun.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))

        // Movement: 2 home workouts (Mon yoga + Mon tick deduplicated, Thu strength) and 2 brisk walks (Wed walk + Fri tick)
        try store.applyAppleHealthBatch(
            .workouts([
                AppleHealthWorkoutSample(startedAt: mon.addingTimeInterval(7 * 3_600), durationSeconds: 25 * 60, activityType: .yoga),
                AppleHealthWorkoutSample(startedAt: wed.addingTimeInterval(17 * 3_600), durationSeconds: 35 * 60, activityType: .walking),
                AppleHealthWorkoutSample(startedAt: thu.addingTimeInterval(8 * 3_600), durationSeconds: 20 * 60, activityType: .traditionalStrengthTraining),
            ]),
            deleting: [],
            checkpoint: AppleHealthCheckpoint(startDate: mon, anchorData: Data([1]))
        )
        try store.saveManualMovementTick(.homeWorkout, on: mon, calendar: calendar)
        try store.saveManualMovementTick(.briskWalk, on: fri, calendar: calendar)

        // Urges: 5 total, 3 rode it out (60%)
        try store.saveUrge(Urge(occurredAt: mon.addingTimeInterval(15 * 3_600 + 15 * 60), cravedFood: "Chocolate", intensity: 4, trigger: .bored, outcome: .rodeItOut))
        try store.saveUrge(Urge(occurredAt: tue.addingTimeInterval(15 * 3_600 + 45 * 60), cravedFood: "Crisps", intensity: 3, trigger: .bored, outcome: .ateSomething))
        try store.saveUrge(Urge(occurredAt: wed.addingTimeInterval(21 * 3_600 + 10 * 60), cravedFood: "Ice cream", intensity: 5, trigger: .stressed, outcome: .rodeItOut))
        try store.saveUrge(Urge(occurredAt: fri.addingTimeInterval(21 * 3_600 + 30 * 60), cravedFood: "Biscuits", intensity: 2, trigger: .tired, outcome: .swappedIt))
        try store.saveUrge(Urge(occurredAt: sun.addingTimeInterval(16 * 3_600), cravedFood: "Cake", intensity: 3, trigger: .sawFood, outcome: .rodeItOut))

        let week = WeeklyReviewWeek.containing(mon, calendar: calendar)
        let review = try store.weeklyReview(for: week, asOf: nextMon, calendar: calendar)

        #expect(review.week == week)
        #expect(review.dayChecks.count == 7)
        #expect(review.loggedDaysCount == 6)
        #expect(review.totalIntakes == 14)
        #expect(abs(review.averageIntakesPerDay - (14.0 / 6.0)) < 0.0001)

        // Days passed for each Day Check
        #expect(review.intakeCheckDaysPassed == 4)
        #expect(review.fastingCheckDaysPassed == 3)
        #expect(review.portionCheckDaysPassed == 4)

        // Fasting Window hours for each day (Mon..Sun)
        #expect(review.dailyFasting.count == 7)
        #expect(review.dailyFasting[0].hours == 13.0)
        #expect(review.dailyFasting[0].check == .pass)
        #expect(!review.dailyFasting[0].reachedStretch)

        #expect(review.dailyFasting[1].hours == 14.5)
        #expect(review.dailyFasting[1].check == .pass)
        #expect(review.dailyFasting[1].reachedStretch)

        #expect(review.dailyFasting[2].hours == 11.5)
        #expect(review.dailyFasting[2].check == .fail)

        #expect(review.dailyFasting[3].hours == 13.0)
        #expect(review.dailyFasting[3].check == .pass)

        #expect(review.dailyFasting[4].hours == 18.0)
        #expect(review.dailyFasting[4].isCapped)
        #expect(review.dailyFasting[4].check == .unlogged)

        #expect(review.dailyFasting[5].hours == nil)
        #expect(review.dailyFasting[5].check == .unlogged)

        #expect(review.dailyFasting[6].hours == nil)
        #expect(review.dailyFasting[6].check == .unlogged)

        // Portion rating counts
        #expect(review.portionRatings == PortionRatingCounts(smaller: 3, asPlanned: 9, larger: 2))
        #expect(review.portionRatings.total == 14)

        // Movement against Targets
        #expect(review.movement.homeWorkouts == 2)
        #expect(review.movement.homeWorkoutTarget == Targets.defaultWeeklyHomeWorkouts)
        #expect(review.movement.briskWalks == 2)
        #expect(review.movement.briskWalkTarget == Targets.defaultWeeklyBriskWalks)

        // Urges by trigger
        #expect(review.totalUrges == 5)
        #expect(review.urgesByTrigger[.bored] == 2)
        #expect(review.urgesByTrigger[.stressed] == 1)
        #expect(review.urgesByTrigger[.tired] == 1)
        #expect(review.urgesByTrigger[.hungry] == 0)
        #expect(review.urgesByTrigger[.social] == 0)
        #expect(review.urgesByTrigger[.sawFood] == 1)

        // Urges by hour of day (0-23)
        #expect(review.urgesByHour.count == 24)
        var expectedHours = Array(repeating: 0, count: 24)
        expectedHours[15] = 2
        expectedHours[16] = 1
        expectedHours[21] = 2
        #expect(review.urgesByHour == expectedHours)

        // Share of Urges ridden out
        #expect(review.urgesRodeItOutCount == 3)
        #expect(review.urgesRodeItOutShare == 0.6)
    }
}

@Test func editingAndBackfillingRecalculateWeeklyReviewImmediately() throws {
    try withWeeklyReviewStore { store, calendar in
        let mon = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
        let tue = try Date.ISO8601FormatStyle().parse("2026-04-21T00:00:00Z")
        let nextMon = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")
        let week = WeeklyReviewWeek.containing(mon, calendar: calendar)

        // Monday: only breakfast at 08:00 (under intake target, creates >18h capped fast for Tuesday)
        var monBreakfast = Intake(occurredAt: mon.addingTimeInterval(8 * 3_600), portionRating: .larger)
        try store.saveIntake(monBreakfast)
        // Tuesday: breakfast at 09:00 and dinner at 18:00 (25h fast -> capped at 18h, unlogged)
        try store.saveIntake(Intake(occurredAt: tue.addingTimeInterval(9 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: tue.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))

        let before = try store.weeklyReview(for: week, asOf: nextMon, calendar: calendar)
        #expect(before.totalIntakes == 3)
        #expect(before.intakeCheckDaysPassed == 1)
        #expect(before.portionCheckDaysPassed == 1)
        #expect(before.fastingCheckDaysPassed == 0)
        #expect(before.portionRatings == PortionRatingCounts(smaller: 0, asPlanned: 2, larger: 1))
        #expect(before.dailyFasting[1].hours == 18.0)
        #expect(before.dailyFasting[1].isCapped)

        // Edit Monday breakfast rating from .larger to .asPlanned
        monBreakfast.portionRating = .asPlanned
        try store.saveIntake(monBreakfast)

        // Backfill Monday dinner at 19:00 -> Monday now passes intake check (2), Tuesday fast becomes 14h (pass + stretch)
        try store.saveIntake(Intake(occurredAt: mon.addingTimeInterval(19 * 3_600), portionRating: .smaller))

        let after = try store.weeklyReview(for: week, asOf: nextMon, calendar: calendar)
        #expect(after.totalIntakes == 4)
        #expect(after.averageIntakesPerDay == 2.0)
        #expect(after.intakeCheckDaysPassed == 2)
        #expect(after.portionCheckDaysPassed == 2)
        #expect(after.fastingCheckDaysPassed == 1)
        #expect(after.portionRatings == PortionRatingCounts(smaller: 1, asPlanned: 3, larger: 0))
        #expect(after.dailyFasting[1].hours == 14.0)
        #expect(!after.dailyFasting[1].isCapped)
        #expect(after.dailyFasting[1].reachedStretch)
        #expect(after.dailyFasting[1].check == .pass)
    }
}

@Test func weeklyReviewUpdatesEmitsWhenRecordsChange() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try HealthStore(databaseURL: folder.appending(path: "rhythm.sqlite"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let mon = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
    let nextMon = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")
    let week = WeeklyReviewWeek.containing(mon, calendar: calendar)

    var iterator = store.weeklyReviewUpdates(for: week, asOf: nextMon, calendar: calendar).makeAsyncIterator()
    let initial = try #require(try await iterator.next())
    #expect(initial.totalIntakes == 0)
    #expect(initial.totalUrges == 0)
    #expect(initial.urgesRodeItOutShare == nil)

    try store.saveUrge(Urge(occurredAt: mon.addingTimeInterval(16 * 3_600), trigger: .bored, outcome: .rodeItOut))

    var latest = initial
    while latest.totalUrges == 0 {
        latest = try #require(try await iterator.next())
    }
    #expect(latest.totalUrges == 1)
    #expect(latest.urgesRodeItOutCount == 1)
    #expect(latest.urgesRodeItOutShare == 1.0)
    #expect(latest.urgesByTrigger[.bored] == 1)
    #expect(latest.urgesByHour[16] == 1)
}

@Test func emptyWeekHasZeroCountsAndNilUrgeShare() throws {
    try withWeeklyReviewStore { store, calendar in
        let mon = try Date.ISO8601FormatStyle().parse("2026-04-20T00:00:00Z")
        let nextMon = try Date.ISO8601FormatStyle().parse("2026-04-27T00:00:00Z")
        let week = WeeklyReviewWeek.containing(mon, calendar: calendar)

        let review = try store.weeklyReview(for: week, asOf: nextMon, calendar: calendar)
        #expect(review.loggedDaysCount == 0)
        #expect(review.totalIntakes == 0)
        #expect(review.averageIntakesPerDay == 0)
        #expect(review.intakeCheckDaysPassed == 0)
        #expect(review.fastingCheckDaysPassed == 0)
        #expect(review.portionCheckDaysPassed == 0)
        #expect(review.dailyFasting.count == 7)
        #expect(review.dailyFasting.allSatisfy { $0.hours == nil && $0.check == .unlogged })
        #expect(review.portionRatings == PortionRatingCounts(smaller: 0, asPlanned: 0, larger: 0))
        #expect(review.movement.homeWorkouts == 0)
        #expect(review.movement.briskWalks == 0)
        #expect(review.totalUrges == 0)
        #expect(review.urgesRodeItOutCount == 0)
        #expect(review.urgesRodeItOutShare == nil)
        #expect(review.urgesByHour == Array(repeating: 0, count: 24))
        #expect(UrgeTrigger.allCases.allSatisfy { review.urgesByTrigger[$0] == 0 })
    }
}

@Test func weeklyReviewWeeksCoversEarliestRecordThroughCurrentWeek() throws {
    try withWeeklyReviewStore { store, calendar in
        let now = try Date.ISO8601FormatStyle().parse("2026-04-22T12:00:00Z") // week of 2026-04-20
        let emptyWeeks = try store.weeklyReviewWeeks(asOf: now, calendar: calendar)
        #expect(emptyWeeks.map(\.key) == ["2026-04-20"])

        // Add a record 2 weeks earlier (week of 2026-04-06).
        let earlier = try Date.ISO8601FormatStyle().parse("2026-04-08T10:00:00Z")
        try store.saveIntake(Intake(occurredAt: earlier, portionRating: .asPlanned))

        let weeks = try store.weeklyReviewWeeks(asOf: now, calendar: calendar)
        #expect(weeks.map(\.key) == ["2026-04-20", "2026-04-13", "2026-04-06"])
    }
}
