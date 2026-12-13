import Foundation
import RhythmCore
import SwiftUI

struct TodayView: View {
    let store: HealthStore
    let date: Date
    let onLogEating: () -> Void
    let onLogUrge: () -> Void

    @State private var currentFast: CurrentFast?
    @State private var todayIntakes: [Intake] = []
    @State private var targets: Targets = .defaults()
    @State private var todayChecks: DayChecks?
    @State private var showingDayLog = false
    @State private var backfillDinnerDate: BackfillSheet?
    @State private var movementTally: WeeklyMovementTally?
    @State private var showingMovementTicks = false
    @State private var movementError: String?

    private var dayInterval: DateInterval? {
        Calendar.current.dateInterval(of: .day, for: date)
    }

    private var todayKey: String {
        Calendar.current.civilDayKey(for: date)
    }

    private var currentWeekKey: String {
        WeeklyReviewWeek.containing(date).key
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            currentFastCard
            primaryActions
            intakeCountCard
            if let todayChecks {
                DayChecksCard(
                    checks: todayChecks,
                    asOf: date,
                    onBackfillDinner: {
                        backfillDinnerDate = BackfillSheet(occurredAt: yesterdayDinnerDefault)
                    }
                )
            }
            movementCard
            if let dayInterval {
                IntakeTimeline(
                    store: store,
                    day: dayInterval,
                    onOpenPastDays: { showingDayLog = true }
                )
            }
        }
        .task(id: date) {
            await observeCurrentFast()
        }
        .task(id: dayInterval) {
            await observeTodayIntakes()
        }
        .task(id: todayKey) {
            await observeTargets()
        }
        .task(id: date) {
            await observeTodayChecks()
        }
        .task(id: currentWeekKey) {
            await observeMovementTally()
        }
        .sheet(isPresented: $showingDayLog) {
            NavigationStack {
                DayLogView(store: store, initialDay: date, referenceDate: date)
            }
        }
        .sheet(item: $backfillDinnerDate) { sheet in
            NavigationStack {
                ManualIntakeView(
                    store: store,
                    occurredAt: sheet.occurredAt,
                    title: "Backfill Dinner"
                )
            }
        }
        .sheet(isPresented: $showingMovementTicks) {
            ManualMovementTicksSheet(store: store, initialDate: date)
        }
    }

    private var currentFastCard: some View {
        JournalCard {
            Text("Time since last Intake")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let currentFast {
                Text(formattedFastDuration(currentFast.elapsed))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .accessibilityIdentifier("current-fast-hours")
                Text("Last Intake at \(currentFast.startedAt.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("No Intake logged yet")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("current-fast-hours")
            }
        }
    }

    private var primaryActions: some View {
        HStack(spacing: 12) {
            Button(action: onLogEating) {
                Label("Log eating", systemImage: "fork.knife")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("log-eating")

            Button(action: onLogUrge) {
                Label("Log urge", systemImage: "flame")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityIdentifier("log-urge")
        }
    }

    private var intakeCountCard: some View {
        JournalCard {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today’s Intakes")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(todayIntakes.count)")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .accessibilityIdentifier("today-intake-count")
                }
                Spacer()
                Text("Target: \(targets.minIntakesPerDay) to \(targets.maxIntakesPerDay)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var yesterdayDinnerDefault: Date {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: date)) ?? date
        return calendar.date(bySettingHour: 19, minute: 0, second: 0, of: yesterday) ?? yesterday
    }

    private var movementCard: some View {
        JournalCard {
            HStack(alignment: .firstTextBaseline) {
                Text("This week’s Movement")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Other days") {
                    showingMovementTicks = true
                }
                .font(.subheadline)
                .accessibilityIdentifier("manage-movement-ticks")
            }

            let tally = movementTally ?? WeeklyMovementTally(
                week: WeeklyReviewWeek.containing(date),
                homeWorkouts: 0,
                briskWalks: 0,
                homeWorkoutTarget: targets.weeklyHomeWorkouts,
                briskWalkTarget: targets.weeklyBriskWalks,
                manualTicks: [],
                healthWorkouts: []
            )

            VStack(spacing: 12) {
                movementRow(for: .homeWorkout, tally: tally)
                Divider()
                movementRow(for: .briskWalk, tally: tally)
            }

            if let movementError {
                Text(movementError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private func movementRow(for kind: MovementKind, tally: WeeklyMovementTally) -> some View {
        let hasManual = tally.hasManualTick(kind, onDayKey: todayKey)
        let hasHealth = tally.hasHealthWorkout(kind, onDayKey: todayKey)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(kind.pluralTitle)
                    .font(.subheadline.weight(.medium))
                Text("\(tally.count(for: kind)) / \(tally.target(for: kind))")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .accessibilityIdentifier("weekly-\(kind.rawValue)-tally")
                if hasHealth {
                    Text("Recorded in Apple Health today")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button {
                toggleManualTick(kind, currentlyTicked: hasManual)
            } label: {
                Label(
                    hasManual ? "Ticked" : "Tick today",
                    systemImage: hasManual ? "checkmark.circle.fill" : "circle"
                )
                .font(.subheadline.weight(.medium))
            }
            .buttonStyle(.bordered)
            .tint(hasManual ? .accentColor : .secondary)
            .controlSize(.small)
            .accessibilityIdentifier("toggle-\(kind.rawValue)-tick")
        }
    }

    private func toggleManualTick(_ kind: MovementKind, currentlyTicked: Bool) {
        movementError = nil
        do {
            if currentlyTicked {
                try store.deleteManualMovementTick(kind, on: date)
            } else {
                try store.saveManualMovementTick(kind, on: date)
            }
        } catch {
            movementError = "Couldn’t update manual tick."
        }
    }

    private func formattedFastDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = max(0, Int(interval / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return "\(minutes)m"
        }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }

    private func observeCurrentFast() async {
        do {
            for try await update in store.currentFastUpdates(asOf: date) {
                currentFast = update
            }
        } catch is CancellationError {
        } catch {
            currentFast = nil
        }
    }

    private func observeTodayIntakes() async {
        guard let dayInterval else { return }
        do {
            for try await update in store.intakeUpdates(in: dayInterval) {
                todayIntakes = update
            }
        } catch is CancellationError {
        } catch {
            todayIntakes = []
        }
    }

    private func observeTargets() async {
        do {
            for try await update in store.targetsUpdates(for: date) {
                targets = update
            }
        } catch is CancellationError {
        } catch {
            targets = .defaults()
        }
    }

    private func observeTodayChecks() async {
        guard let dayInterval else { return }
        do {
            for try await updates in store.dayChecksUpdates(in: dayInterval, asOf: date) {
                todayChecks = updates.first
            }
        } catch is CancellationError {
        } catch {
            todayChecks = nil
        }
    }

    private func observeMovementTally() async {
        do {
            for try await update in store.weeklyMovementTallyUpdates(containing: date) {
                movementTally = update
            }
        } catch is CancellationError {
        } catch {
            movementTally = nil
        }
    }
}

private struct BackfillSheet: Identifiable {
    let id = UUID()
    let occurredAt: Date
}

private struct ManualMovementTicksSheet: View {
    let store: HealthStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedDay: Date
    @State private var tally: WeeklyMovementTally?
    @State private var errorMessage: String?

    init(store: HealthStore, initialDate: Date) {
        self.store = store
        _selectedDay = State(initialValue: initialDate)
    }

    private var selectedDayKey: String {
        Calendar.current.civilDayKey(for: selectedDay)
    }

    private var selectedWeekKey: String {
        WeeklyReviewWeek.containing(selectedDay).key
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Day", selection: $selectedDay, displayedComponents: .date)
                        .accessibilityIdentifier("movement-tick-day-picker")
                }

                Section {
                    ForEach(MovementKind.allCases, id: \.self) { kind in
                        VStack(alignment: .leading, spacing: 4) {
                            Toggle(kind.title, isOn: tickBinding(for: kind))
                                .accessibilityIdentifier("sheet-toggle-\(kind.rawValue)-tick")
                            if tally?.hasHealthWorkout(kind, onDayKey: selectedDayKey) == true {
                                Text("Already recorded in Apple Health on this day. A manual tick counts once.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Manual ticks")
                } footer: {
                    Text("Add or remove a manual tick for any workout not recorded in Apple Health.")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Movement ticks")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SheetActionButton("Done", .confirm) { dismiss() }
                        .accessibilityIdentifier("close-movement-ticks")
                }
            }
            .task(id: selectedWeekKey) {
                await observeSelectedWeek()
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, idealWidth: 420, minHeight: 320)
        #endif
    }

    private func tickBinding(for kind: MovementKind) -> Binding<Bool> {
        Binding(
            get: { tally?.hasManualTick(kind, onDayKey: selectedDayKey) ?? false },
            set: { isOn in
                errorMessage = nil
                do {
                    if isOn {
                        try store.saveManualMovementTick(kind, on: selectedDay)
                    } else {
                        try store.deleteManualMovementTick(kind, on: selectedDay)
                    }
                } catch {
                    errorMessage = "Couldn’t update manual tick."
                }
            }
        )
    }

    private func observeSelectedWeek() async {
        do {
            for try await update in store.weeklyMovementTallyUpdates(containing: selectedDay) {
                tally = update
            }
        } catch is CancellationError {
        } catch {
            tally = nil
        }
    }
}
