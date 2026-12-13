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

    private var dayInterval: DateInterval? {
        Calendar.current.dateInterval(of: .day, for: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            currentFastCard
            primaryActions
            intakeCountCard
            if let dayInterval {
                IntakeTimeline(store: store, day: dayInterval)
            }
        }
        .task(id: date) {
            await observeCurrentFast()
        }
        .task(id: dayInterval) {
            await observeTodayIntakes()
        }
        .task(id: Calendar.current.civilDayKey(for: date)) {
            await observeTargets()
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
}
