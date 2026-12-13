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

    var body: some View {
        Form {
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
