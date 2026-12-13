import Foundation
import RhythmCore
import SwiftUI

internal enum SetupCompletion {
    static var key: String {
        #if DEBUG
        if let testStore = ProcessInfo.processInfo.environment["RHYTHM_TEST_STORE"],
           UUID(uuidString: testStore) != nil {
            return "healthTracker.onboardingCompleted.\(testStore)"
        }
        #endif
        return "healthTracker.onboardingCompleted"
    }

    static var skipForTesting: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["RHYTHM_SKIP_SETUP"] == "1"
        #else
        false
        #endif
    }
}

struct FirstRunSetupView: View {
    let store: HealthStore
    let finish: () -> Void

    @State private var minIntakes = Targets.defaultMinIntakesPerDay
    @State private var maxIntakes = Targets.defaultMaxIntakesPerDay
    @State private var fastingPassHours = Targets.defaultFastingPassHours
    @State private var fastingStretchHours = Targets.defaultFastingStretchHours
    @State private var weeklyHomeWorkouts = Targets.defaultWeeklyHomeWorkouts
    @State private var weeklyBriskWalks = Targets.defaultWeeklyBriskWalks
    @State private var portionRule = ""
    @State private var error: String?
    #if os(iOS)
    @State private var appleHealth = AppleHealthAccess.shared
    @State private var requestingAccess = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section("Eating rhythm") {
                    Stepper("Minimum Intakes: \(minIntakes)", value: $minIntakes, in: 1...maxIntakes)
                    Stepper("Maximum Intakes: \(maxIntakes)", value: $maxIntakes, in: minIntakes...10)
                    Stepper("Fasting Window pass: \(fastingPassHours) h", value: $fastingPassHours, in: 8...fastingStretchHours)
                    Stepper("Fasting Window stretch: \(fastingStretchHours) h", value: $fastingStretchHours, in: fastingPassHours...24)
                }

                Section {
                    TextField("e.g. One normal plate, no seconds", text: $portionRule)
                        .accessibilityIdentifier("setup-portion-rule")
                } header: {
                    Text("Portion Rule")
                } footer: {
                    Text("Shown next to the Portion Rating buttons whenever you log eating.")
                }

                Section("Weekly Movement") {
                    Stepper("Home Workouts: \(weeklyHomeWorkouts)", value: $weeklyHomeWorkouts, in: 0...14)
                    Stepper("Brisk Walks: \(weeklyBriskWalks)", value: $weeklyBriskWalks, in: 0...14)
                }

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
        let targets = Targets(
            effectiveFromDay: Calendar.current.civilDayKey(for: now),
            minIntakesPerDay: minIntakes,
            maxIntakesPerDay: maxIntakes,
            fastingPassHours: fastingPassHours,
            fastingStretchHours: fastingStretchHours,
            weeklyHomeWorkouts: weeklyHomeWorkouts,
            weeklyBriskWalks: weeklyBriskWalks,
            portionRule: portionRule.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: now
        )
        do {
            try store.saveTargets(targets)
            finish()
        } catch {
            self.error = "Your Targets couldn’t be saved. Try again."
        }
    }

    #if os(iOS)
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
