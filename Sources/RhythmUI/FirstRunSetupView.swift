import Foundation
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
    let finish: () -> Void

    @State private var error: String?
    #if os(iOS)
    @State private var appleHealth = AppleHealthAccess.shared
    @State private var requestingAccess = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                #if os(iOS)
                Section("Apple Health") {
                    Text("Read workouts from Apple Health to track your weekly movement.")
                    if appleHealth.isAvailable {
                        Button("Continue with Apple Health", action: requestHealthAccess)
                            .disabled(requestingAccess)
                        if requestingAccess { ProgressView("Requesting access…") }
                    } else {
                        Text("Apple Health isn’t available on this device.")
                            .foregroundStyle(.secondary)
                    }
                }
                #else
                Section("Rhythm") {
                    Text("Log your eating occasions and review your rhythm.")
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
                    #if os(iOS)
                    Button("Skip", action: finish)
                        .disabled(requestingAccess)
                        .accessibilityIdentifier("setup-skip-health")
                    #else
                    SheetActionButton("Finish setup", .confirm, action: finish)
                        .accessibilityIdentifier("setup-finish")
                    #endif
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
        .frame(minWidth: 475, idealWidth: 540, minHeight: 340)
        #endif
        .interactiveDismissDisabled()
    }

    #if os(iOS)
    private func requestHealthAccess() {
        requestingAccess = true
        Task {
            defer { requestingAccess = false }
            do {
                try await appleHealth.requestAccess()
                finish()
            } catch {
                self.error = "Apple Health access couldn’t be requested. You can continue without it."
            }
        }
    }
    #endif
}
