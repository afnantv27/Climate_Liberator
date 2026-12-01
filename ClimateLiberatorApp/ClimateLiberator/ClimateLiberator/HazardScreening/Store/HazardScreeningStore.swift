import Foundation
import Combine

/// Screening packs (imported or run here) and the latest result for each site.
/// Like every store, new packs stay in memory until saved, and quitting asks
/// about unsaved ones.
@MainActor
final class HazardScreeningStore: ObservableObject {
    static let toolFolderKey = "hazardScreening.toolFolder"

    @Published private(set) var packs: [HazardScreeningPack] = []
    @Published private(set) var unsavedIDs: Set<UUID> = []
    @Published private(set) var latestBySite: [String: SiteScreening] = [:]
    @Published private(set) var isRunning = false
    @Published private(set) var isInstalling = false
    @Published var statusMessage = ""
    @Published var toolFolderPath: String {
        didSet { defaults.set(toolFolderPath, forKey: Self.toolFolderKey) }
    }

    let folder: JSONDocumentFolder<HazardScreeningPack>
    private let persists: Bool
    private let defaults: UserDefaults

    init(folder: JSONDocumentFolder<HazardScreeningPack> = .appData("HazardScreening"),
         loadFromDisk: Bool = true, defaults: UserDefaults = .standard) {
        self.folder = folder
        self.persists = loadFromDisk
        self.defaults = defaults
        self.toolFolderPath = defaults.string(forKey: Self.toolFolderKey) ?? Self.guessToolFolder() ?? ""
        if loadFromDisk {
            load()
            UnsavedWorkRegistry.register(self)
        }
    }

    // MARK: Reading

    func screening(forSite id: UUID) -> SiteScreening? { latestBySite[id.uuidString] }

    func isUnsaved(_ id: UUID) -> Bool { unsavedIDs.contains(id) }

    /// The physrisk script provider for the configured folder.
    var scriptProvider: ScriptScreeningProvider? {
        toolFolderPath.isEmpty ? nil : ScriptScreeningProvider(toolFolder: URL(fileURLWithPath: toolFolderPath, isDirectory: true))
    }

    // MARK: Adding results

    func add(_ pack: HazardScreeningPack) {
        packs.append(pack)
        packs.sort { $0.generatedAt > $1.generatedAt }
        unsavedIDs.insert(pack.id)
        refreshLatest()
        let empty = pack.sites.flatMap(\.readings).allSatisfy { $0.value == nil }
        statusMessage = empty
            ? "Screening returned no data for these sites. Check the pack warnings."
            : "Screened \(pack.sites.count) site(s) with \(pack.provider.name). Save to keep the results."
    }

    func importPack(from url: URL) {
        do {
            add(try HazardScreeningPackReader.read(contentsOf: url))
        } catch {
            statusMessage = "Could not import \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }

    func run(_ provider: HazardScreeningProvider, sites: [ScreeningSite]) async {
        guard !isRunning else { return }
        if let reason = provider.unavailableReason {
            statusMessage = reason
            return
        }
        isRunning = true
        statusMessage = "Screening \(sites.count) site(s) with \(provider.displayName)…"
        defer { isRunning = false }
        do {
            add(try await provider.screen(sites))
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Installs the physrisk tool into its folder (downloads from PyPI).
    func installTool() async {
        guard let provider = scriptProvider, !isInstalling else { return }
        isInstalling = true
        statusMessage = "Installing the screening tool (physrisk and its libraries)…"
        defer { isInstalling = false }
        do {
            _ = try await provider.install()
            statusMessage = "Screening tool installed. You can screen sites now."
        } catch {
            statusMessage = error.localizedDescription
        }
        objectWillChange.send()  // readiness is read from disk
    }

    // MARK: Saving and removing

    @discardableResult
    func save(_ id: UUID) -> Bool {
        guard let pack = packs.first(where: { $0.id == id }) else { return false }
        guard persists else {
            unsavedIDs.remove(id)
            return true
        }
        do {
            try folder.write(pack)
            unsavedIDs.remove(id)
            statusMessage = "Saved \(pack.title)."
            return true
        } catch {
            statusMessage = "Could not save \(pack.title): \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func saveAll() -> Bool {
        unsavedIDs.reduce(true) { ok, id in save(id) && ok }
    }

    /// Removes a pack; a saved file goes to the Trash.
    func remove(_ id: UUID) {
        guard let pack = packs.first(where: { $0.id == id }) else { return }
        do {
            if persists { try folder.trash(id) }
            packs.removeAll { $0.id == id }
            unsavedIDs.remove(id)
            refreshLatest()
            statusMessage = "Removed \(pack.title)."
        } catch {
            statusMessage = "Could not remove \(pack.title): \(error.localizedDescription)"
        }
    }

    // MARK: Internals

    private func refreshLatest() {
        latestBySite = HazardScreeningEngine.latestBySite(packs)
    }

    private func load() {
        let result = folder.loadAll()
        packs = result.documents.sorted { $0.generatedAt > $1.generatedAt }
        refreshLatest()
        if !result.unreadable.isEmpty {
            statusMessage = "\(result.unreadable.count) screening file(s) could not be read and were skipped."
        }
    }

    /// The repository's tool folder, if the app was installed from a checkout on the Desktop.
    private static func guessToolFolder() -> String? {
        let candidate = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop/Climate-Liberator/tools/hazard_screening")
        return FileManager.default.fileExists(atPath: candidate.appendingPathComponent("screen_sites.py").path) ? candidate.path : nil
    }
}

extension HazardScreeningStore: UnsavedWorkProviding {
    var unsavedWorkKind: String { "Hazard screenings" }
    var unsavedItemNames: [String] { packs.filter { unsavedIDs.contains($0.id) }.map(\.title) }
    func saveAllUnsavedWork() -> Bool { saveAll() }
    var unsavedWorkStatus: String { statusMessage }
}
