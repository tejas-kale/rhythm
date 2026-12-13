import Foundation
import RhythmCore
import Testing

private func withDayChecksStore(
    _ body: (HealthStore, Calendar, Date) throws -> Void
) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try HealthStore(databaseURL: folder.appending(path: "rhythm.sqlite"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let baseDay = try Date.ISO8601FormatStyle().parse("2026-04-10T00:00:00Z")
    try body(store, calendar, baseDay)
}

@Test func emptyDayIsUnloggedForEveryCheck() throws {
    try withDayChecksStore { store, calendar, day in
        let interval = try #require(calendar.dateInterval(of: .day, for: day))
        let asOf = day.addingTimeInterval(20 * 3_600)

        let checks = try store.dayChecks(in: interval, asOf: asOf, calendar: calendar)
        #expect(checks.count == 1)
        let today = try #require(checks.first)
        #expect(today.day == day)
        #expect(today.intakeCount == 0)
        #expect(today.intakeCheck == .unlogged)
        #expect(today.fastingWindow == nil)
        #expect(today.fastingCheck == .unlogged)
        #expect(today.portionCheck == .unlogged)
    }
}

@Test func intakeCountBoundariesFollowTargetsRange() throws {
    try withDayChecksStore { store, calendar, day0 in
        let day1 = try #require(calendar.date(byAdding: .day, value: 1, to: day0))
        let day2 = try #require(calendar.date(byAdding: .day, value: 2, to: day0))
        let day3 = try #require(calendar.date(byAdding: .day, value: 3, to: day0))
        let day4 = try #require(calendar.date(byAdding: .day, value: 4, to: day0))
        let end = try #require(calendar.date(byAdding: .day, value: 5, to: day0))

        // day0: 0 intakes -> unlogged
        // day1: 1 intake -> under
        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(12 * 3_600), portionRating: .asPlanned))
        // day2: 2 intakes -> pass
        try store.saveIntake(Intake(occurredAt: day2.addingTimeInterval(10 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: day2.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))
        // day3: 3 intakes -> pass
        try store.saveIntake(Intake(occurredAt: day3.addingTimeInterval(9 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: day3.addingTimeInterval(13 * 3_600), portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: day3.addingTimeInterval(19 * 3_600), portionRating: .asPlanned))
        // day4: 4 intakes -> over
        for hour in [8, 12, 16, 20] {
            try store.saveIntake(Intake(occurredAt: day4.addingTimeInterval(Double(hour) * 3_600), portionRating: .asPlanned))
        }

        let checks = try store.dayChecks(
            in: DateInterval(start: day0, end: end),
            asOf: end,
            calendar: calendar
        )
        #expect(checks.map(\.intakeCount) == [0, 1, 2, 3, 4])
        #expect(checks.map(\.intakeCheck) == [.unlogged, .under, .pass, .pass, .over])
    }
}

@Test func overnightFastAcrossMidnightIgnoresUnloggedPlainCoffee() throws {
    try withDayChecksStore { store, calendar, today in
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let dinner = yesterday.addingTimeInterval(19 * 3_600)
        // Plain coffee at 07:00 is intentionally never logged as an Intake.
        let breakfast = today.addingTimeInterval(9 * 3_600)
        let lunch = today.addingTimeInterval(13 * 3_600)

        try store.saveIntake(Intake(occurredAt: dinner, portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: breakfast, portionRating: .asPlanned))
        try store.saveIntake(Intake(occurredAt: lunch, portionRating: .smaller))

        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))
        let checks = try store.dayChecks(
            in: DateInterval(start: yesterday, end: tomorrow),
            asOf: tomorrow,
            calendar: calendar
        )
        #expect(checks.count == 2)

        let yesterdayChecks = checks[0]
        #expect(yesterdayChecks.fastingWindow == nil)
        #expect(yesterdayChecks.fastingCheck == .unlogged)

        let todayChecks = checks[1]
        let fast = try #require(todayChecks.fastingWindow)
        #expect(fast.startedAt == dinner)
        #expect(fast.endedAt == breakfast)
        #expect(fast.duration(asOf: tomorrow) == 14 * 3_600)
        #expect(todayChecks.fastingCheck == .pass)
        #expect(todayChecks.reachedFastingStretch)
        #expect(!todayChecks.needsFastingBackfillCue(asOf: tomorrow))
    }
}

@Test func fastingCheckFailsBelowPassHoursAndCapsOverEighteenHours() throws {
    try withDayChecksStore { store, calendar, day0 in
        let day1 = try #require(calendar.date(byAdding: .day, value: 1, to: day0))
        let day2 = try #require(calendar.date(byAdding: .day, value: 2, to: day0))
        let end = try #require(calendar.date(byAdding: .day, value: 3, to: day0))

        // day0 last intake at 21:00, day1 first intake at 08:00 -> 11h fast (fail)
        try store.saveIntake(Intake(occurredAt: day0.addingTimeInterval(21 * 3_600)))
        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(8 * 3_600)))
        // day1 last intake at 12:00 (missed dinner), day2 first intake at 09:00 -> 21h (> 18h cap)
        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(12 * 3_600)))
        try store.saveIntake(Intake(occurredAt: day2.addingTimeInterval(9 * 3_600)))

        let checks = try store.dayChecks(
            in: DateInterval(start: day0, end: end),
            asOf: end,
            calendar: calendar
        )
        #expect(checks[1].fastingCheck == .fail)
        #expect(!checks[1].reachedFastingStretch)

        let cappedWindow = try #require(checks[2].fastingWindow)
        #expect(cappedWindow.isCapped(asOf: end))
        #expect(cappedWindow.duration(asOf: end) == 18 * 3_600)
        #expect(checks[2].fastingCheck == .unlogged)
        #expect(checks[2].needsFastingBackfillCue(asOf: end))
    }
}

@Test func portionCheckFailsWhenAnyIntakeIsRatedLarger() throws {
    try withDayChecksStore { store, calendar, day0 in
        let day1 = try #require(calendar.date(byAdding: .day, value: 1, to: day0))
        let end = try #require(calendar.date(byAdding: .day, value: 2, to: day0))

        try store.saveIntake(Intake(occurredAt: day0.addingTimeInterval(10 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: day0.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))

        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(10 * 3_600), portionRating: .smaller))
        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(14 * 3_600), portionRating: .larger))
        try store.saveIntake(Intake(occurredAt: day1.addingTimeInterval(19 * 3_600), portionRating: .asPlanned))

        let checks = try store.dayChecks(
            in: DateInterval(start: day0, end: end),
            asOf: end,
            calendar: calendar
        )
        #expect(checks[0].portionCheck == .pass)
        #expect(checks[1].portionCheck == .fail)
    }
}

@Test func editingOrDeletingAnIntakeRecalculatesFastingWindowAndChecks() throws {
    try withDayChecksStore { store, calendar, today in
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: today))
        let tomorrow = try #require(calendar.date(byAdding: .day, value: 1, to: today))

        let dinner = Intake(occurredAt: yesterday.addingTimeInterval(19 * 3_600), portionRating: .asPlanned)
        var breakfast = Intake(occurredAt: today.addingTimeInterval(8 * 3_600), portionRating: .asPlanned)
        try store.saveIntake(dinner)
        try store.saveIntake(breakfast)

        let before = try #require(try store.dayChecks(on: today, asOf: tomorrow, calendar: calendar))
        let beforeFast = try #require(before.fastingWindow)
        #expect(beforeFast.duration(asOf: tomorrow) == 13 * 3_600)
        #expect(before.fastingCheck == .pass)
        #expect(before.portionCheck == .pass)

        // Move breakfast earlier to 06:30 (11.5h fast -> fail) and rate larger (portion -> fail)
        breakfast.occurredAt = today.addingTimeInterval(6.5 * 3_600)
        breakfast.portionRating = .larger
        try store.saveIntake(breakfast)

        let afterEdit = try #require(try store.dayChecks(on: today, asOf: tomorrow, calendar: calendar))
        let afterEditFast = try #require(afterEdit.fastingWindow)
        #expect(afterEditFast.duration(asOf: tomorrow) == 11.5 * 3_600)
        #expect(afterEdit.fastingCheck == .fail)
        #expect(afterEdit.portionCheck == .fail)

        // Delete breakfast -> day becomes unlogged across all checks
        try store.deleteIntake(id: breakfast.id)

        let afterDelete = try #require(try store.dayChecks(on: today, asOf: tomorrow, calendar: calendar))
        #expect(afterDelete.intakeCount == 0)
        #expect(afterDelete.intakeCheck == .unlogged)
        #expect(afterDelete.fastingCheck == .unlogged)
        #expect(afterDelete.portionCheck == .unlogged)
    }
}

@Test func pastDayIsJudgedAgainstOlderTargetsInEffectThatDay() throws {
    try withDayChecksStore { store, calendar, _ in
        let april4 = try Date.ISO8601FormatStyle().parse("2026-04-04T00:00:00Z")
        let april5 = try Date.ISO8601FormatStyle().parse("2026-04-05T00:00:00Z")
        let april10 = try Date.ISO8601FormatStyle().parse("2026-04-10T00:00:00Z")
        let april11 = try Date.ISO8601FormatStyle().parse("2026-04-11T00:00:00Z")
        let april12 = try Date.ISO8601FormatStyle().parse("2026-04-12T00:00:00Z")

        try store.saveTargets(
            Targets(
                effectiveFromDay: "2026-04-01",
                minIntakesPerDay: 2,
                maxIntakesPerDay: 3,
                fastingPassHours: 12,
                fastingStretchHours: 14,
                portionRule: "One plate"
            )
        )
        try store.saveTargets(
            Targets(
                effectiveFromDay: "2026-04-10",
                minIntakesPerDay: 1,
                maxIntakesPerDay: 2,
                fastingPassHours: 14,
                fastingStretchHours: 16,
                portionRule: "One bowl"
            )
        )

        // April 5: 3 intakes + 13h fast -> passes older targets (2-3 intakes, 12h fast)
        try store.saveIntake(Intake(occurredAt: april4.addingTimeInterval(20 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april5.addingTimeInterval(9 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april5.addingTimeInterval(13 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april5.addingTimeInterval(19 * 3_600)))

        // April 11: same 3 intakes + 13h fast -> fails newer targets (1-2 intakes -> over, 14h fast -> fail)
        try store.saveIntake(Intake(occurredAt: april10.addingTimeInterval(20 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april11.addingTimeInterval(9 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april11.addingTimeInterval(13 * 3_600)))
        try store.saveIntake(Intake(occurredAt: april11.addingTimeInterval(19 * 3_600)))

        let onApril5 = try #require(try store.dayChecks(on: april5, asOf: april12, calendar: calendar))
        #expect(onApril5.targets.maxIntakesPerDay == 3)
        #expect(onApril5.targets.fastingPassHours == 12)
        #expect(onApril5.intakeCheck == .pass)
        #expect(onApril5.fastingCheck == .pass)

        let onApril11 = try #require(try store.dayChecks(on: april11, asOf: april12, calendar: calendar))
        #expect(onApril11.targets.maxIntakesPerDay == 2)
        #expect(onApril11.targets.fastingPassHours == 14)
        #expect(onApril11.intakeCheck == .over)
        #expect(onApril11.fastingCheck == .fail)
    }
}

@Test func dayChecksUpdatesEmitsWhenIntakesChange() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = try HealthStore(databaseURL: folder.appending(path: "rhythm.sqlite"))
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    let today = try Date.ISO8601FormatStyle().parse("2026-04-10T00:00:00Z")
    let dayInterval = try #require(calendar.dateInterval(of: .day, for: today))
    let asOf = today.addingTimeInterval(20 * 3_600)

    var iterator = store.dayChecksUpdates(in: dayInterval, asOf: asOf, calendar: calendar).makeAsyncIterator()
    let initial = try #require(try await iterator.next()?.first)
    #expect(initial.intakeCheck == .unlogged)

    try store.saveIntake(Intake(occurredAt: today.addingTimeInterval(10 * 3_600), portionRating: .asPlanned))
    try store.saveIntake(Intake(occurredAt: today.addingTimeInterval(18 * 3_600), portionRating: .asPlanned))

    var latest = initial
    while latest.intakeCount < 2 {
        latest = try #require(try await iterator.next()?.first)
    }
    #expect(latest.intakeCheck == .pass)
    #expect(latest.portionCheck == .pass)
}
