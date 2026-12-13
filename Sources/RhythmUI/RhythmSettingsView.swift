import Foundation
import RhythmCore
import SwiftUI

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
