import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Run, import and export controls, shared by the client card and the portfolio view.
struct HazardScreeningActions: View {
    @ObservedObject var store: HazardScreeningStore
    /// The sites a run or export covers.
    let sites: [ScreeningSite]
    let accent: Color

    @State private var showingSettings = false

    private var provider: ScriptScreeningProvider? { store.scriptProvider }
    private var ready: Bool { provider?.unavailableReason == nil && provider != nil }

    var body: some View {
        HStack(spacing: 8) {
            if store.isRunning { ProgressView().controlSize(.small) }
            Menu {
                Button("Import Screening Pack…", action: importPack)
                Button("Export Sites CSV…", action: exportSites).disabled(sites.isEmpty)
                Divider()
                Button("Save Screening Results") { store.saveAll() }.disabled(store.unsavedIDs.isEmpty)
                Button("Screening Tool…") { showingSettings = true }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .fixedSize()
            .help("Import, export, save, set up the tool")

            Button {
                if ready, let provider {
                    Task { await store.run(provider, sites: sites) }
                } else {
                    showingSettings = true
                }
            } label: {
                Label(ready ? "Screen \(sites.count) Site\(sites.count == 1 ? "" : "s")" : "Set Up Screening…",
                      systemImage: "drop.triangle")
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .disabled(store.isRunning || (ready && sites.isEmpty))
            .help(ready ? "Run flood and heat screening with OS-Climate physrisk (needs internet)"
                        : (provider?.unavailableReason ?? "Choose the screening tool folder"))
        }
        .sheet(isPresented: $showingSettings) {
            ScreeningToolSettingsSheet(store: store)
        }
    }

    private func importPack() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a hazard screening pack (.json) written by a screening tool."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.importPack(from: url)
    }

    private func exportSites() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "sites.csv"
        panel.message = "Sites for the screening tool: python screen_sites.py sites.csv -o pack.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ScreeningSiteExport.csv(sites).write(to: url, atomically: true, encoding: .utf8)
            store.statusMessage = "Exported \(sites.count) site(s) to \(url.lastPathComponent)."
        } catch {
            store.statusMessage = "Could not export sites: \(error.localizedDescription)"
        }
    }
}
