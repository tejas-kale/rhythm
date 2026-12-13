import Foundation
import RhythmCore
import SwiftUI

struct IntakeTimeline: View {
    let store: HealthStore
    let day: DateInterval
    var title: String = "Today’s Log"
    var emptyMessage: String = "Nothing logged today."
    var onOpenPastDays: (() -> Void)? = nil

    @State private var intakes: [Intake] = []
    @State private var urges: [Urge] = []
    @State private var selectedIntake: Intake?
    @State private var selectedUrge: Urge?
    @State private var loadFailed = false

    private enum DayLogEntry: Identifiable {
        case intake(Intake)
        case urge(Urge)

        var id: String {
            switch self {
            case .intake(let intake): "intake-\(intake.id.uuidString)"
            case .urge(let urge): "urge-\(urge.id.uuidString)"
            }
        }

        var occurredAt: Date {
            switch self {
            case .intake(let intake): intake.occurredAt
            case .urge(let urge): urge.occurredAt
            }
        }
    }

    private var entries: [DayLogEntry] {
        let combined: [DayLogEntry] = intakes.map(DayLogEntry.intake) + urges.map(DayLogEntry.urge)
        return combined.sorted { lhs, rhs in
            if lhs.occurredAt != rhs.occurredAt {
                return lhs.occurredAt < rhs.occurredAt
            }
            return lhs.id < rhs.id
        }
    }

    var body: some View {
        JournalCard {
            HStack {
                Text(title)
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
                Text("Entries couldn’t be loaded.")
                    .foregroundStyle(.secondary)
            } else if entries.isEmpty {
                Text(emptyMessage)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(entries) { entry in
                    Divider()
                    switch entry {
                    case .intake(let intake):
                        Button {
                            selectedIntake = intake
                        } label: {
                            intakeRow(intake)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Edits this Intake")
                        .accessibilityIdentifier("intake-row")
                    case .urge(let urge):
                        Button {
                            selectedUrge = urge
                        } label: {
                            urgeRow(urge)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Edits this Urge")
                        .accessibilityIdentifier("urge-row")
                    }
                }
            }
        }
        .task(id: day) {
            await withTaskGroup(of: Void.self) { group in
                group.addTask {
                    await observeIntakes()
                }
                group.addTask {
                    await observeUrges()
                }
            }
        }
        .sheet(item: $selectedIntake) { intake in
            NavigationStack {
                IntakeEditSheet(store: store, intake: intake) {
                    selectedIntake = nil
                }
            }
        }
        .sheet(item: $selectedUrge) { urge in
            NavigationStack {
                UrgeEditSheet(store: store, urge: urge) {
                    selectedUrge = nil
                }
            }
        }
    }

    private func observeIntakes() async {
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

    private func observeUrges() async {
        do {
            for try await update in store.urgeUpdates(in: day) {
                urges = update
                loadFailed = false
            }
        } catch is CancellationError {
        } catch {
            loadFailed = true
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

    private func urgeRow(_ urge: Urge) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(urge.cravedFood.isEmpty ? "Urge" : "Urge: \(urge.cravedFood)")
                    .font(.subheadline.weight(.semibold))
                Text("\(urge.trigger.title), \(urge.intensity)/5, \(urge.outcome.title)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(urge.occurredAt, format: .dateTime.hour().minute())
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

private struct UrgeEditSheet: View {
    let store: HealthStore
    let urge: Urge
    let onSaved: () -> Void
    @State private var confirmDelete = false
    @State private var deleteFailed = false

    var body: some View {
        LogUrgeView(
            store: store,
            prefill: urge,
            title: "Edit Urge",
            onRequestDelete: { confirmDelete = true },
            onSaved: onSaved
        )
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .destructiveAction) {
                Button("Delete", role: .destructive) { confirmDelete = true }
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("delete-urge")
            }
            #endif
        }
        .confirmationDialog("Delete this Urge?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                do {
                    try store.deleteUrge(id: urge.id)
                    onSaved()
                } catch {
                    deleteFailed = true
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if urge.linkedIntakeID != nil {
                Text("Its linked Intake will remain in your log.")
            }
        }
        .alert("Urge couldn’t be deleted", isPresented: $deleteFailed) {
            Button("OK", role: .cancel) {}
        }
    }
}
