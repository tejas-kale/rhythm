import Foundation
import RhythmCore
import SwiftUI

struct LogUrgeView: View {
    @Environment(\.dismiss) private var dismiss
    let store: HealthStore
    let title: String
    let isEditing: Bool
    let onRequestDelete: (() -> Void)?
    let onSaved: (() -> Void)?

    @State private var draft: Urge
    @State private var cravedFoodText: String
    @State private var portionRule = ""
    @State private var pendingLinkedIntakeUrge: Urge?
    @State private var showError = false

    init(
        store: HealthStore,
        occurredAt: Date = Date(),
        prefill: Urge? = nil,
        title: String = "Log Urge",
        onRequestDelete: (() -> Void)? = nil,
        onSaved: (() -> Void)? = nil
    ) {
        self.store = store
        self.title = title
        self.isEditing = prefill != nil
        self.onRequestDelete = onRequestDelete
        self.onSaved = onSaved
        let initial = prefill ?? Urge(occurredAt: occurredAt)
        _draft = State(initialValue: initial)
        _cravedFoodText = State(initialValue: initial.cravedFood)
    }

    var body: some View {
        Group {
            if let urge = pendingLinkedIntakeUrge {
                linkedIntakePrompt(for: urge)
            } else {
                urgeForm
            }
        }
        .formStyle(.grouped)
        .navigationTitle(pendingLinkedIntakeUrge == nil ? title : "Log Linked Intake")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .frame(minWidth: 450, minHeight: 520)
        #endif
        .task(id: Calendar.current.civilDayKey(for: draft.occurredAt)) {
            portionRule = (try? store.targets(for: draft.occurredAt).portionRule) ?? ""
        }
        .toolbar {
            if pendingLinkedIntakeUrge != nil {
                ToolbarItem(placement: .cancellationAction) {
                    SheetActionButton("Back", .dismiss) {
                        pendingLinkedIntakeUrge = nil
                    }
                    .accessibilityIdentifier("back-to-urge")
                }
            } else {
                ToolbarItem(placement: .cancellationAction) {
                    SheetActionButton("Cancel", .dismiss) { dismiss() }
                        .accessibilityIdentifier("close-urge")
                }
                ToolbarItem(placement: .confirmationAction) {
                    SheetActionButton("Save Urge", .confirm, action: handleSave)
                        .accessibilityIdentifier("save-urge")
                }
            }
        }
        .alert("Urge couldn’t be saved", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        }
    }

    private var urgeForm: some View {
        Form {
            Section("Time") {
                DatePicker("Time", selection: $draft.occurredAt)
                    .accessibilityIdentifier("urge-time")
            }

            Section("Craved Food") {
                TextField("What did you crave?", text: $cravedFoodText, axis: .vertical)
                    .lineLimit(2...4)
                    .accessibilityIdentifier("urge-craved-food")
            }

            Section("Intensity") {
                HStack(spacing: 8) {
                    ForEach(Urge.intensityRange, id: \.self) { level in
                        intensityButton(level)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Trigger") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(UrgeTrigger.allCases, id: \.self) { trigger in
                        triggerButton(trigger)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Outcome") {
                VStack(spacing: 8) {
                    ForEach(UrgeOutcome.allCases, id: \.self) { outcome in
                        outcomeButton(outcome)
                    }
                }
                .padding(.vertical, 4)
            }

            #if os(iOS)
            if let onRequestDelete {
                Section {
                    Button("Delete Urge", role: .destructive, action: onRequestDelete)
                        .accessibilityIdentifier("delete-urge")
                }
            }
            #endif
        }
    }

    private func linkedIntakePrompt(for urge: Urge) -> some View {
        Form {
            Section {
                Text("Log an Intake at \(urge.occurredAt.formatted(date: .omitted, time: .shortened))? Tap a Portion Rating to save both.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("linked-intake-prompt")

                if !portionRule.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Portion Rule")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(portionRule)
                            .font(.subheadline)
                    }
                    .padding(.vertical, 2)
                }

                VStack(spacing: 8) {
                    ForEach(PortionRating.allCases, id: \.self) { rating in
                        Button {
                            saveWithLinkedIntake(urge: urge, rating: rating)
                        } label: {
                            HStack {
                                Text(rating.title)
                                    .font(.body.weight(.medium))
                                Spacer()
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 12)
                            .background(Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("linked-portion-rating-\(rating.rawValue)")
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Portion Rating")
            }

            Section {
                Button("Save Urge without Intake") {
                    saveUrgeOnly(urge)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .accessibilityIdentifier("decline-linked-intake")
            }
        }
    }

    private func intensityButton(_ level: Int) -> some View {
        let isSelected = draft.intensity == level
        return Button {
            draft.intensity = level
        } label: {
            Text("\(level)")
                .font(.headline.monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.08),
                    in: .rect(cornerRadius: 10)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Intensity \(level)")
        .accessibilityIdentifier("urge-intensity-\(level)")
    }

    private func triggerButton(_ trigger: UrgeTrigger) -> some View {
        let isSelected = draft.trigger == trigger
        return Button {
            draft.trigger = trigger
        } label: {
            Text(trigger.title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 8)
                .background(
                    isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08),
                    in: .rect(cornerRadius: 10)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("urge-trigger-\(trigger.accessibilitySlug)")
    }

    private func outcomeButton(_ outcome: UrgeOutcome) -> some View {
        let isSelected = draft.outcome == outcome
        return Button {
            draft.outcome = outcome
        } label: {
            HStack {
                Text(outcome.title)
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
        .accessibilityIdentifier("urge-outcome-\(outcome.accessibilitySlug)")
    }

    private func handleSave() {
        var urge = draft
        urge.cravedFood = cravedFoodText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !isEditing && urge.outcome == .ateSomething {
            pendingLinkedIntakeUrge = urge
            return
        }
        saveUrgeOnly(urge)
    }

    private func saveUrgeOnly(_ urge: Urge) {
        do {
            try store.saveUrge(urge)
            if let onSaved { onSaved() } else { dismiss() }
        } catch {
            showError = true
        }
    }

    private func saveWithLinkedIntake(urge: Urge, rating: PortionRating) {
        let linkedIntake = Intake(occurredAt: urge.occurredAt, portionRating: rating)
        do {
            try store.saveUrge(urge, linkedIntake: linkedIntake)
            if let onSaved { onSaved() } else { dismiss() }
        } catch {
            showError = true
        }
    }
}
