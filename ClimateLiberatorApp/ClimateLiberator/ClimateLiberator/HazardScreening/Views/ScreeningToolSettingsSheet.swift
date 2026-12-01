import SwiftUI
import AppKit

/// Where the screening tool lives, whether it is installed, and installing it.
struct ScreeningToolSettingsSheet: View {
    @ObservedObject var store: HazardScreeningStore
    @Environment(\.dismiss) private var dismiss

    private var provider: ScriptScreeningProvider? { store.scriptProvider }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hazard Screening Tool").font(.title3.weight(.semibold))
            Text("Screening runs OS-Climate physrisk (Apache-2.0) in its own Python environment and reads public flood and heat data from the internet. Only site coordinates leave this Mac.")
                .font(.callout).foregroundStyle(DSStyle.subtle).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField("Tool folder", text: $store.toolFolderPath).textFieldStyle(.roundedBorder)
                Button("Choose…", action: chooseFolder)
            }
            state
            if !store.statusMessage.isEmpty {
                Text(store.statusMessage).font(.caption).foregroundStyle(DSStyle.subtle)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).disabled(store.isInstalling)
            }
        }
        .padding(20)
        .frame(width: 540)
    }

    @ViewBuilder
    private var state: some View {
        if let provider, provider.isInstalled {
            Label("Ready", systemImage: "checkmark.circle").foregroundStyle(DSStyle.good)
        } else if let provider, provider.hasScript {
            VStack(alignment: .leading, spacing: 8) {
                Label("Not installed", systemImage: "arrow.down.circle").foregroundStyle(DSStyle.warning)
                Text("Install creates a Python environment in the tool folder and downloads physrisk and its libraries from PyPI (about 700 MB). Needs Python 3.11 or later, e.g. from Homebrew (brew install python@3.12) or python.org.")
                    .font(.caption).foregroundStyle(DSStyle.faint).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Install Screening Tool") { Task { await store.installTool() } }
                        .disabled(store.isInstalling)
                    if store.isInstalling { ProgressView().controlSize(.small) }
                }
            }
        } else {
            Label("Choose the tools/hazard_screening folder of the Climate Liberator repository.", systemImage: "folder.badge.questionmark")
                .foregroundStyle(DSStyle.warning).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = "Choose the tools/hazard_screening folder."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        store.toolFolderPath = url.path
    }
}
