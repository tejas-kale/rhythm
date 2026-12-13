import Foundation
import RhythmCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

#if os(macOS)
struct MacSettingsView: View {
    let store: HealthStore

    var body: some View {
        TabView {
            Tab("Targets", systemImage: "target") {
                TargetsSettingsView(store: store)
            }
            Tab("Data & Backup", systemImage: "externaldrive") {
                DataBackupSettingsView(store: store)
            }
        }
        .frame(minWidth: 500, idealWidth: 540, minHeight: 440, idealHeight: 520)
    }
}
#endif

#if os(iOS)
struct RhythmSettingsView: View {
    let store: HealthStore

    @State private var loaded = TargetsDraft(from: .defaults())
    @State private var draft = TargetsDraft(from: .defaults())
    @State private var savedToday = false
    @State private var saveError: String?

    private var hasChanges: Bool {
        draft.normalized != loaded.normalized
    }

    var body: some View {
        Form {
            TargetsFormSections(draft: $draft, savedToday: savedToday)

            Section("On this device") {
                NavigationLink {
                    AppleHealthSettingsView()
                } label: {
                    Label("Apple Health", systemImage: "heart.text.clipboard")
                }
                .accessibilityIdentifier("settings-apple-health")
                NavigationLink {
                    EveningReminderSettingsView()
                } label: {
                    Label("Evening reminder", systemImage: "bell")
                }
                .accessibilityIdentifier("settings-reminder")
                NavigationLink {
                    DataBackupSettingsView(store: store)
                } label: {
                    Label("Data & Backup", systemImage: "externaldrive")
                }
                .accessibilityIdentifier("settings-data-backup")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                SheetActionButton("Save Targets", .confirm, action: saveTargets)
                    .disabled(!hasChanges)
                    .accessibilityIdentifier("settings-save-targets")
            }
        }
        .task {
            loadTargets()
        }
        .onChange(of: draft) { _, _ in
            if hasChanges { savedToday = false }
        }
        .alert("Targets couldn’t be saved", isPresented: Binding(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private func loadTargets() {
        let current = (try? store.targets(for: Date())) ?? .defaults()
        let currentDraft = TargetsDraft(from: current)
        loaded = currentDraft
        draft = currentDraft
    }

    private func saveTargets() {
        let now = Date()
        do {
            let saved = try store.updateTargets(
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
            let savedDraft = TargetsDraft(from: saved)
            loaded = savedDraft
            draft = savedDraft
            savedToday = true
        } catch {
            saveError = "Your Targets couldn’t be saved. Try again."
        }
    }
}

private struct EveningReminderSettingsView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var nudges = NudgeCoordinator.shared
    @State private var authorizationError = false

    var body: some View {
        Form {
            switch nudges.authorization {
            case .notDetermined:
                Section {
                    Button("Allow Notifications") {
                        Task {
                            do { try await nudges.requestAuthorization() }
                            catch { authorizationError = true }
                        }
                    }
                    .accessibilityIdentifier("allow-reminder-notifications")
                }
            case .denied:
                Section {
                    Text("Notifications are turned off in iPhone Settings.")
                        .foregroundStyle(.secondary)
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            default:
                EmptyView()
            }

            Section {
                Toggle("Evening reminder", isOn: Binding(
                    get: { nudges.preferences.isEnabled },
                    set: { nudges.setEnabled($0) }
                ))
                .accessibilityIdentifier("evening-reminder-toggle")

                if nudges.preferences.isEnabled {
                    DatePicker(
                        "Time",
                        selection: Binding(
                            get: { nudges.preferences.time.date(on: Date(), calendar: calendar) ?? Date() },
                            set: { nudges.setTime(NudgeClockTime($0, calendar: calendar)) }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .accessibilityIdentifier("evening-reminder-time")
                }
            } footer: {
                Text("Sends one reminder at this time if you haven’t logged an Intake that day.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Evening reminder")
        .task(id: scenePhase) {
            if scenePhase == .active {
                await nudges.refreshAuthorization()
            }
        }
        .alert("Notifications couldn’t be enabled", isPresented: $authorizationError) {
            Button("OK", role: .cancel) {}
        }
    }
}

private struct AppleHealthSettingsView: View {
    @State private var access = AppleHealthAccess.shared
    @State private var requesting = false
    @State private var failure = false

    var body: some View {
        Form {
            Section {
                if access.isAvailable {
                    Button(access.hasRequestedAccess ? "Review Apple Health access" : "Request Apple Health access", action: request)
                        .disabled(requesting)
                    if access.hasRequestedAccess {
                        Button("Refresh Apple Health data") { Task { await access.refresh() } }
                            .disabled(access.isRefreshing || requesting)
                    }
                    if access.isRefreshing || requesting { ProgressView() }
                    if let message = access.refreshMessage {
                        Text(message).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text("Apple Health isn’t available on this device.")
                }
            } footer: {
                Text("Rhythm reads the workouts you choose to share in Apple Health.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Apple Health")
        .alert("Apple Health access couldn’t be requested", isPresented: $failure) {
            Button("OK", role: .cancel) {}
        }
    }

    private func request() {
        requesting = true
        Task {
            defer { requesting = false }
            do { try await access.requestAccess() }
            catch { failure = true }
        }
    }
}
#endif

#if os(macOS)
private struct TargetsSettingsView: View {
    let store: HealthStore

    @State private var loaded = TargetsDraft(from: .defaults())
    @State private var draft = TargetsDraft(from: .defaults())
    @State private var savedToday = false
    @State private var saveError: String?

    private var hasChanges: Bool {
        draft.normalized != loaded.normalized
    }

    var body: some View {
        Form {
            TargetsFormSections(draft: $draft, savedToday: savedToday)

            Section {
                HStack {
                    if let saveError {
                        Text(saveError)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Save Targets", action: saveTargets)
                        .buttonStyle(.borderedProminent)
                        .disabled(!hasChanges)
                        .accessibilityIdentifier("settings-save-targets")
                }
            }
        }
        .formStyle(.grouped)
        .task {
            loadTargets()
        }
        .onChange(of: draft) { _, _ in
            if hasChanges { savedToday = false }
        }
    }

    private func loadTargets() {
        let current = (try? store.targets(for: Date())) ?? .defaults()
        let currentDraft = TargetsDraft(from: current)
        loaded = currentDraft
        draft = currentDraft
    }

    private func saveTargets() {
        let now = Date()
        saveError = nil
        do {
            let saved = try store.updateTargets(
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
            let savedDraft = TargetsDraft(from: saved)
            loaded = savedDraft
            draft = savedDraft
            savedToday = true
        } catch {
            saveError = "Your Targets couldn’t be saved. Try again."
        }
    }
}
#endif

private struct TargetsDraft: Equatable {
    var minIntakes: Int
    var maxIntakes: Int
    var fastingPassHours: Int
    var fastingStretchHours: Int
    var weeklyHomeWorkouts: Int
    var weeklyBriskWalks: Int
    var portionRule: String

    init(from targets: Targets) {
        let clampedMax = min(max(targets.maxIntakesPerDay, 1), 10)
        let clampedMin = min(max(targets.minIntakesPerDay, 1), clampedMax)
        let clampedStretch = min(max(targets.fastingStretchHours, 8), 24)
        let clampedPass = min(max(targets.fastingPassHours, 8), clampedStretch)
        self.minIntakes = clampedMin
        self.maxIntakes = clampedMax
        self.fastingPassHours = clampedPass
        self.fastingStretchHours = clampedStretch
        self.weeklyHomeWorkouts = min(max(targets.weeklyHomeWorkouts, 0), 14)
        self.weeklyBriskWalks = min(max(targets.weeklyBriskWalks, 0), 14)
        self.portionRule = targets.portionRule
    }

    var normalized: TargetsDraft {
        var copy = self
        copy.portionRule = portionRule.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy
    }
}

private struct TargetsFormSections: View {
    @Binding var draft: TargetsDraft
    let savedToday: Bool

    var body: some View {
        Section {
            Stepper("Minimum Intakes: \(draft.minIntakes)", value: $draft.minIntakes, in: 1...draft.maxIntakes)
                .accessibilityIdentifier("settings-min-intakes")
            Stepper("Maximum Intakes: \(draft.maxIntakes)", value: $draft.maxIntakes, in: draft.minIntakes...10)
                .accessibilityIdentifier("settings-max-intakes")
            Stepper("Fasting Window pass: \(draft.fastingPassHours) h", value: $draft.fastingPassHours, in: 8...draft.fastingStretchHours)
                .accessibilityIdentifier("settings-fasting-pass")
            Stepper("Fasting Window stretch: \(draft.fastingStretchHours) h", value: $draft.fastingStretchHours, in: draft.fastingPassHours...24)
                .accessibilityIdentifier("settings-fasting-stretch")
        } header: {
            Text("Eating rhythm")
        } footer: {
            Text(
                savedToday
                    ? "Saved from today onward. Past days keep the Targets they were judged against."
                    : "Changes apply from today onward. Past days keep the Targets they were judged against."
            )
        }

        Section {
            TextField("e.g. One normal plate, no seconds", text: $draft.portionRule)
                .accessibilityIdentifier("settings-portion-rule")
        } header: {
            Text("Portion Rule")
        } footer: {
            Text("Shown next to the Portion Rating buttons whenever you log eating.")
        }

        Section("Weekly Movement") {
            Stepper("Home Workouts: \(draft.weeklyHomeWorkouts)", value: $draft.weeklyHomeWorkouts, in: 0...14)
                .accessibilityIdentifier("settings-home-workouts")
            Stepper("Brisk Walks: \(draft.weeklyBriskWalks)", value: $draft.weeklyBriskWalks, in: 0...14)
                .accessibilityIdentifier("settings-brisk-walks")
        }
    }
}
