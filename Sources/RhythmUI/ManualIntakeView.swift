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
    @State private var activePhase = 0
    @State private var showError = false

    init(
        store: HealthStore,
        occurredAt: Date = Date(),
        prefill: Intake? = nil,
        title: String = "Log Intake",
        onRequestDelete: (() -> Void)? = nil,
        onSaved: (() -> Void)? = nil
    ) {
        self.store = store
        self.title = title
        self.onRequestDelete = onRequestDelete
        self.onSaved = onSaved
        _draft = State(initialValue: prefill ?? Intake(occurredAt: occurredAt))
    }

    var body: some View {
        Form {
            Section {
                TextField("Dish name (optional)", text: $draft.label)
                    .accessibilityIdentifier("intake-label")
                DatePicker("Date and time", selection: $draft.occurredAt)
                Picker("Intake kind", selection: $draft.kind) {
                    ForEach(IntakeKind.allCases, id: \.self) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
            }
            IntakeSignalsSections(store: store, draft: $draft, phase: activePhase)
            if !draft.slipHabits(activePhase: activePhase).isEmpty {
                Section("Slip context") {
                    TextField("Context (optional)", text: $draft.slipContext.orEmpty)
                }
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
        .task(id: draft.occurredAt) {
            do {
                activePhase = try store.phase(at: draft.occurredAt) ?? 0
            } catch {
                showError = true
            }
        }
        .alert("Intake couldn’t be updated", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        }
    }

    private func save() {
        var intake = draft
        intake.label = intake.label.trimmingCharacters(in: .whitespacesAndNewlines)
        intake.slipContext = intake.slipContext.flatMap { context in
            let trimmed = context.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if intake.kind != .beverage || intake.liquidSugar {
            intake.breaksFast = true
        }
        do {
            try store.saveIntake(intake)
            if let onSaved { onSaved() } else { dismiss() }
        } catch {
            showError = true
        }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String {
        get { self ?? "" }
        set { self = newValue.isEmpty ? nil : newValue }
    }
}
