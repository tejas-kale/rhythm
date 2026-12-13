import Foundation
import RhythmCore
import SwiftUI

internal enum SetupCompletion {
    static var key: String {
        #if DEBUG
        if let testStore = ProcessInfo.processInfo.environment["RHYTHM_TEST_STORE"],
           UUID(uuidString: testStore) != nil {
            return "rhythm.v2.setupCompleted.\(testStore)"
        }
        #endif
        return "rhythm.v2.setupCompleted"
    }

    static var skipForTesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["RHYTHM_SKIP_SETUP"] == "1"
        #else
        false
        #endif
    }

    static var isTesting: Bool {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        return env["RHYTHM_SKIP_SETUP"] == "1" || env["RHYTHM_TEST_STORE"] != nil
        #else
        false
        #endif
    }
}

struct FirstRunSetupView: View {
    let store: HealthStore
    let finish: () -> Void

    @State private var draft = TargetsDraft(from: .defaults())
    @State private var error: String?
    #if os(iOS)
    @State private var appleHealth = AppleHealthAccess.shared
    @State private var requestingAccess = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                TargetsFormSections(draft: $draft, identifierPrefix: "setup")

                #if os(iOS)
                Section("Apple Health") {
                    Text("Read workouts from Apple Health to track your weekly Movement. If you skip or deny access, you can still use manual ticks.")
                    if appleHealth.isAvailable {
                        Button(
                            appleHealth.hasRequestedAccess ? "Apple Health Connected" : "Connect Apple Health",
                            action: requestHealthAccess
                        )
                        .disabled(requestingAccess)
                        .accessibilityIdentifier("setup-connect-health")
                        if requestingAccess { ProgressView("Requesting access…") }
                    } else {
                        Text("Apple Health isn’t available on this device.")
                            .foregroundStyle(.secondary)
                    }
                }
                #endif
            }
            .formStyle(.grouped)
            .navigationTitle("Set Up Rhythm")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SheetActionButton("Finish setup", .confirm, action: saveAndFinish)
                        #if os(iOS)
                        .disabled(requestingAccess)
                        #endif
                        .accessibilityIdentifier("setup-finish")
                }
            }
            .alert("Setup couldn’t continue", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
        #if os(macOS)
        .frame(minWidth: 475, idealWidth: 540, minHeight: 460)
        #endif
        .interactiveDismissDisabled()
    }

    private func saveAndFinish() {
        let now = Date()
        do {
            try store.updateTargets(
                minIntakesPerDay: draft.minIntakes,
                maxIntakesPerDay: draft.maxIntakes,
                fastingPassHours: draft.fastingPassHours,
                fastingStretchHours: draft.fastingStretchHours,
                weeklyHomeWorkouts: draft.weeklyHomeWorkouts,
                weeklyBriskWalks: draft.weeklyBriskWalks,
                portionRule: draft.portionRule,
                effectiveFrom: now,
                createdAt: now
            )
            #if os(iOS)
            requestEveningReminderAuthorizationIfNeeded()
            #endif
            finish()
        } catch {
            self.error = "Your Targets couldn’t be saved. Try again."
        }
    }

    #if os(iOS)
    private func requestEveningReminderAuthorizationIfNeeded() {
        guard !SetupCompletion.isTesting else { return }
        let nudges = NudgeCoordinator.shared
        guard nudges.preferences.isEnabled else { return }
        Task {
            await nudges.refreshAuthorization()
            guard nudges.authorization == .notDetermined else { return }
            try? await nudges.requestAuthorization()
        }
    }

    private func requestHealthAccess() {
        requestingAccess = true
        Task {
            defer { requestingAccess = false }
            do {
                try await appleHealth.requestAccess()
            } catch {
                self.error = "Apple Health access couldn’t be requested. You can continue without it."
            }
        }
    }
    #endif
}
