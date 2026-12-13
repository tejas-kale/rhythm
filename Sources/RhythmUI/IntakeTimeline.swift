import Foundation
import RhythmCore
import SwiftUI

struct IntakeTimeline: View {
    let store: HealthStore
    let day: DateInterval

    @State private var transitions: [PhaseTransition] = []
    @State private var intakes: [Intake] = []
    @State private var selection: Intake?
    @State private var loadFailed = false

    var body: some View {
        JournalCard {
            Text("Intake Timeline")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if loadFailed {
                Text("Intake couldn’t be loaded.")
                    .foregroundStyle(.secondary)
            } else if intakes.isEmpty {
                Text("No Intake logged today.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(intakes) { intake in
                    Divider()
                    Button {
                        selection = intake
                    } label: {
                        intakeRow(intake)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Edits this Intake")
                    .accessibilityIdentifier("intake-row")
                }
            }
        }
        .task(id: day) {
            do {
                for try await update in store.intakeUpdates(in: day) {
                    intakes = update
                    loadFailed = false
                }
            } catch is CancellationError {
            } catch {
                loadFailed = true
            }
        }
        .task {
            do {
                for try await update in store.phaseTransitionUpdates() { transitions = update }
            } catch is CancellationError {
            } catch {
                transitions = []
            }
        }
        .sheet(item: $selection) { intake in
            NavigationStack {
                IntakeEditSheet(store: store, intake: intake) {
                    selection = nil
                }
            }
        }
    }

    private func intakeRow(_ intake: Intake) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: intake.kind.icon)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(intake.title)
                    .font(.subheadline.weight(.semibold))
                let phase = PhaseTransition.phase(at: intake.occurredAt, in: transitions)
                if !intake.slipHabits(activePhase: phase).isEmpty {
                    Text("Slip")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.secondary.opacity(0.13), in: Capsule())
                        .foregroundStyle(.secondary)
                    if let context = intake.slipContext {
                        Text(context)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Text(intake.occurredAt, format: .dateTime.hour().minute())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(minHeight: 44, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct IntakeEditSheet: View {
    let store: HealthStore
    let intake: Intake
    let onSaved: () -> Void
    @State private var confirmDelete = false
    @State private var deleteFailed = false

    var body: some View {
        ManualIntakeView(
            store: store,
            prefill: intake,
            title: "Edit Intake",
            onRequestDelete: { confirmDelete = true },
            onSaved: onSaved
        )
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .destructiveAction) {
                Button("Delete", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("delete-intake")
            }
            #endif
        }
        .confirmationDialog("Delete this Intake?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                do {
                    try store.deleteIntake(id: intake.id)
                    onSaved()
                } catch {
                    deleteFailed = true
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Intake couldn’t be deleted", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        }
    }
}
