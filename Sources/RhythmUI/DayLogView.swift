import Foundation
import RhythmCore
import SwiftUI

struct DayLogView: View {
    @Environment(\.dismiss) private var dismiss

    let store: HealthStore
    let referenceDate: Date

    @State private var selectedDay: Date
    @State private var dayChecks: DayChecks?
    @State private var pendingSheet: PendingIntakeSheet?

    init(store: HealthStore, initialDay: Date, referenceDate: Date = Date()) {
        self.store = store
        self.referenceDate = referenceDate
        _selectedDay = State(initialValue: Calendar.current.startOfDay(for: initialDay))
    }

    private var calendar: Calendar { Calendar.current }

    private var todayStart: Date {
        calendar.startOfDay(for: referenceDate)
    }

    private var dayInterval: DateInterval? {
        calendar.dateInterval(of: .day, for: selectedDay)
    }

    private var isToday: Bool {
        calendar.isDate(selectedDay, inSameDayAs: referenceDate)
    }

    private var evaluationAsOf: Date {
        if isToday {
            return referenceDate
        }
        return dayInterval?.end ?? referenceDate
    }

    var body: some View {
        JournalPage {
            dayNavigator

            if let dayChecks {
                DayChecksCard(
                    checks: dayChecks,
                    asOf: evaluationAsOf,
                    onBackfillDinner: {
                        pendingSheet = PendingIntakeSheet(
                            occurredAt: previousDayDinnerDefault,
                            title: "Backfill Dinner"
                        )
                    }
                )
            }

            if let dayInterval {
                IntakeTimeline(
                    store: store,
                    day: dayInterval,
                    title: isToday ? "Today’s Log" : "Day’s Log",
                    emptyMessage: isToday ? "Nothing logged today." : "Nothing logged on this day."
                )
            }
        }
        .navigationTitle("Day Log")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .frame(minWidth: 500, minHeight: 540)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SheetActionButton("Done", .dismiss) { dismiss() }
                    .accessibilityIdentifier("close-day-log")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    pendingSheet = PendingIntakeSheet(
                        occurredAt: defaultIntakeTimeForSelectedDay,
                        title: isToday ? "Log Eating" : "Add Intake"
                    )
                } label: {
                    Label("Add Intake", systemImage: "plus")
                }
                .accessibilityIdentifier("add-past-intake")
            }
        }
        .task(id: selectedDay) {
            await observeDayChecks()
        }
        .sheet(item: $pendingSheet) { sheet in
            NavigationStack {
                ManualIntakeView(
                    store: store,
                    occurredAt: sheet.occurredAt,
                    title: sheet.title
                )
            }
        }
    }

    private var dayNavigator: some View {
        JournalCard {
            HStack(spacing: 12) {
                Button {
                    stepDay(by: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 36, height: 36)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous day")
                .accessibilityIdentifier("day-log-previous")

                Spacer()

                DatePicker(
                    "Day",
                    selection: Binding(
                        get: { selectedDay },
                        set: { selectedDay = calendar.startOfDay(for: min($0, todayStart)) }
                    ),
                    in: ...todayStart,
                    displayedComponents: .date
                )
                .labelsHidden()
                .accessibilityIdentifier("day-log-picker")

                Spacer()

                Button {
                    stepDay(by: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 36, height: 36)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isToday)
                .accessibilityLabel("Next day")
                .accessibilityIdentifier("day-log-next")
            }
        }
    }

    private var defaultIntakeTimeForSelectedDay: Date {
        if isToday {
            return referenceDate
        }
        return calendar.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDay) ?? selectedDay
    }

    private var previousDayDinnerDefault: Date {
        let previousDay = calendar.date(byAdding: .day, value: -1, to: selectedDay) ?? selectedDay
        return calendar.date(bySettingHour: 19, minute: 0, second: 0, of: previousDay) ?? previousDay
    }

    private func stepDay(by delta: Int) {
        guard let target = calendar.date(byAdding: .day, value: delta, to: selectedDay) else { return }
        selectedDay = min(calendar.startOfDay(for: target), todayStart)
    }

    private func observeDayChecks() async {
        guard let dayInterval else { return }
        do {
            for try await updates in store.dayChecksUpdates(in: dayInterval, asOf: evaluationAsOf) {
                dayChecks = updates.first
            }
        } catch is CancellationError {
        } catch {
            dayChecks = nil
        }
    }
}

private struct PendingIntakeSheet: Identifiable {
    let id = UUID()
    let occurredAt: Date
    let title: String
}
