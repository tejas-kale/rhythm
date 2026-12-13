import Foundation
import RhythmCore
import SwiftUI

struct ManualIntakeView: View {
    @Environment(\.dismiss) private var dismiss
    let store: HealthStore
    let title: String
    let onRequestDelete: (() -> Void)?
    let onSaved: (() -> Void)?

    @State private var draft: Intake
    @State private var noteText: String
    @State private var portionRule = ""
    @State private var showError = false

    init(
        store: HealthStore,
        occurredAt: Date = Date(),
        prefill: Intake? = nil,
        title: String = "Log Eating",
        onRequestDelete: (() -> Void)? = nil,
        onSaved: (() -> Void)? = nil
    ) {
        self.store = store
        self.title = title
        self.onRequestDelete = onRequestDelete
        self.onSaved = onSaved
        let initial = prefill ?? Intake(occurredAt: occurredAt)
        _draft = State(initialValue: initial)
        _noteText = State(initialValue: initial.note ?? "")
    }

    var body: some View {
        Form {
            Section("Time") {
                DatePicker("Time", selection: $draft.occurredAt)
                    .accessibilityIdentifier("intake-time")
            }

            Section {
                if !portionRule.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Portion Rule")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(portionRule)
                            .font(.subheadline)
                            .accessibilityIdentifier("log-eating-portion-rule")
                    }
                    .padding(.vertical, 2)
                }

                VStack(spacing: 8) {
                    ForEach(PortionRating.allCases, id: \.self) { rating in
                        ratingButton(for: rating)
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Portion Rating")
            } footer: {
                if portionRule.isEmpty {
                    Text("Rate this eating occasion against your planned portion.")
                }
            }

            Section("Note") {
                TextField("What did you eat? (optional)", text: $noteText, axis: .vertical)
                    .lineLimit(2...4)
                    .accessibilityIdentifier("intake-note")
            }

            #if os(iOS)
            if let onRequestDelete {
                Section {
                    Button("Delete Intake", role: .destructive, action: onRequestDelete)
                        .accessibilityIdentifier("delete-intake")
                }
            }
            #endif
        }
        .formStyle(.grouped)
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .frame(minWidth: 450, minHeight: 420)
        #endif
        .task(id: Calendar.current.civilDayKey(for: draft.occurredAt)) {
            portionRule = (try? store.targets(for: draft.occurredAt).portionRule) ?? ""
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                SheetActionButton("Cancel", .dismiss) { dismiss() }
                    .accessibilityIdentifier("close-log")
            }
            ToolbarItem(placement: .confirmationAction) {
                SheetActionButton("Save Intake", .confirm, action: save)
                    .accessibilityIdentifier("save-intake")
            }
        }
        .alert("Intake couldn’t be saved", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func ratingButton(for rating: PortionRating) -> some View {
        let isSelected = draft.portionRating == rating
        return Button {
            draft.portionRating = rating
        } label: {
            HStack {
                Text(rating.title)
                    .font(.body.weight(isSelected ? .semibold : .regular))
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .background(
                isSelected ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.08),
                in: .rect(cornerRadius: 12)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("portion-rating-\(rating.rawValue)")
    }

    private func save() {
        var intake = draft
        let trimmed = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        intake.note = trimmed.isEmpty ? nil : trimmed
        do {
            try store.saveIntake(intake)
            if let onSaved { onSaved() } else { dismiss() }
        } catch {
            showError = true
        }
    }
}
