import Foundation

/// Runs `tools/hazard_screening/screen_sites.py` (OS-Climate physrisk) as a separate
/// process. Python and physrisk live in the tool's own `.venv`, created once by
/// `install()` (the tool's `setup.sh`), so the app ships no Python code.
struct ScriptScreeningProvider: HazardScreeningProvider {
    let toolFolder: URL

    var id: String { "physrisk-script" }
    var displayName: String { "OS-Climate physrisk" }
    var pythonURL: URL { toolFolder.appendingPathComponent(".venv/bin/python") }
    var scriptURL: URL { toolFolder.appendingPathComponent("screen_sites.py") }
    var setupURL: URL { toolFolder.appendingPathComponent("setup.sh") }

    var hasScript: Bool { FileManager.default.fileExists(atPath: scriptURL.path) }
    var isInstalled: Bool { FileManager.default.isExecutableFile(atPath: pythonURL.path) }

    var unavailableReason: String? {
        if !hasScript {
            return "screen_sites.py not found in \(toolFolder.path). Choose the tools/hazard_screening folder."
        }
        if !isInstalled {
            return "The screening tool is not installed yet."
        }
        return nil
    }

    /// Creates the tool's Python environment and installs physrisk (internet needed).
    /// Returns the setup log.
    func install() async throws -> String {
        guard hasScript else { throw ToolProcess.Failure(message: unavailableReason ?? "Tool folder not found.") }
        let log = FileManager.default.temporaryDirectory.appendingPathComponent("hazard-screening-setup-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: log) }
        let status = try await ToolProcess.run(URL(fileURLWithPath: "/bin/bash"), arguments: [setupURL.path],
                                               in: toolFolder, log: log)
        let output = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        guard status == 0, isInstalled else {
            throw ToolProcess.Failure(message: "Setup failed (exit \(status)). " + ToolProcess.tail(output))
        }
        return output
    }

    func screen(_ sites: [ScreeningSite]) async throws -> HazardScreeningPack {
        if let reason = unavailableReason { throw ToolProcess.Failure(message: reason) }
        guard !sites.isEmpty else { throw ToolProcess.Failure(message: "No sites with coordinates to screen.") }

        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("hazard-screening-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }

        let sitesURL = work.appendingPathComponent("sites.csv")
        let packURL = work.appendingPathComponent("pack.json")
        let logURL = work.appendingPathComponent("log.txt")
        try ScreeningSiteExport.csv(sites).write(to: sitesURL, atomically: true, encoding: .utf8)

        let status = try await ToolProcess.run(pythonURL, arguments: [scriptURL.path, sitesURL.path, "-o", packURL.path],
                                               in: toolFolder, log: logURL)
        let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        // Exit 1 means the tool ran but found no data at all; the pack still explains why.
        guard status == 0 || status == 1, FileManager.default.fileExists(atPath: packURL.path) else {
            throw ToolProcess.Failure(message: "Screening failed (exit \(status)). " + ToolProcess.tail(log))
        }
        return try HazardScreeningPackReader.read(contentsOf: packURL)
    }
}
