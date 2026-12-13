import Foundation
import RhythmCore
import SwiftUI

struct IntakeTimeline: View {
    let store: HealthStore
    let day: DateInterval
    var emptyMessage: String = "No Intake logged today."
    var onOpenPastDays: (() -> Void)? = nil

    @State private var intakes: [Intake] = []
    @State private var selection: Intake?
    @State private var loadFailed = false

    var body: some View {
        JournalCard {
            HStack {
                Text("Intake Timeline")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let onOpenPastDays {
                    Button("Past days", action: onOpenPastDays)
                        .font(.subheadline)
                        .accessibilityIdentifier("open-day-log")
                }
            }
            if loadFailed {
                Text("Intake couldn’t be loaded.")
                    .foregroundStyle(.secondary)
            } else if intakes.isEmpty {
                Text(emptyMessage)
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
            VStack(alignment: .leading, spacing: 2) {
                Text(intake.portionRating.title)
                    .font(.subheadline.weight(.semibold))
                if let note = intake.note, !note.isEmpty {
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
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
