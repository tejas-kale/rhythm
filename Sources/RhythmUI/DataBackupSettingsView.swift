import Foundation
import RhythmCore
import SwiftUI

#if os(iOS)
import UIKit
#endif

public struct DataBackupSettingsView: View {
    private let store: HealthStore

    @State private var isExporting = false
    @State private var failure: String?
    #if os(iOS)
    @State private var shareArtifact: HealthDataExportArtifact?
    @State private var isSharing = false
    #endif

    public init(store: HealthStore) {
        self.store = store
    }

    public var body: some View {
        Form {
            Section {
                Button {
                    Task { await export() }
                } label: {
                    if isExporting {
                        ProgressView("Preparing export…")
                    } else {
                        Label("Export Data…", systemImage: "square.and.arrow.up")
                    }
                }
                .disabled(isExporting)
                .accessibilityIdentifier("export-health-data")
                if let failure {
                    Text(failure)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Export")
            } footer: {
                Text("Exports a stand-alone SQLite database.")
            }
            #if os(macOS)
            MacBackupSettingsSection(store: store)
            #endif
        }
        .formStyle(.grouped)
        #if os(iOS)
        .navigationTitle("Data & Backup")
        #endif
        #if os(iOS)
        .sheet(isPresented: $isSharing, onDismiss: cleanShareArtifact) {
            if let shareArtifact {
                HealthDataShareSheet(url: shareArtifact.url)
            }
        }
        #endif
    }

    private func export() async {
        guard !isExporting else { return }
        isExporting = true
        failure = nil
        defer { isExporting = false }
        do {
            #if os(macOS)
            try await MacHealthDataExport.save(store: store)
            #else
            let artifact = try await HealthDataExporter(store: store).prepare()
            shareArtifact = artifact
            isSharing = true
            #endif
        } catch is CancellationError {
        } catch {
            failure = "Couldn’t export your data. \(error.localizedDescription)"
        }
    }

    #if os(iOS)
    private func cleanShareArtifact() {
        let artifact = shareArtifact
        shareArtifact = nil
        Task.detached(priority: .utility) { try? artifact?.discard() }
    }
    #endif
}

#if os(iOS)
private struct HealthDataShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif
