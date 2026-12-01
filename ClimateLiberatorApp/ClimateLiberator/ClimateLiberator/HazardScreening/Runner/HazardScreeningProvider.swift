import Foundation

/// A hazard-screening tool the app can run. Every provider returns the same pack
/// format, so views, saved results and IFRS S2 drafting don't change when a model
/// is updated, swapped or joined by another one. To add a tool, conform to this
/// protocol (or have the tool write a pack file and import it).
protocol HazardScreeningProvider {
    var id: String { get }
    var displayName: String { get }
    /// Why the provider can't run right now (e.g. not set up), or nil when ready.
    var unavailableReason: String? { get }
    func screen(_ sites: [ScreeningSite]) async throws -> HazardScreeningPack
}

/// Reads and checks pack files written by any screening tool.
nonisolated enum HazardScreeningPackReader {
    nonisolated enum ReadError: LocalizedError, Equatable, Sendable {
        case unsupportedSchema(Int)
        case unreadable(String)

        var errorDescription: String? {
            switch self {
            case .unsupportedSchema(let version):
                return "This pack uses format version \(version); this app reads version \(HazardScreeningPack.supportedSchemaVersion). Update the app or the screening tool."
            case .unreadable(let detail):
                return "Not a hazard screening pack: \(detail)"
            }
        }
    }

    static func read(_ data: Data, fileName: String = "") throws -> HazardScreeningPack {
        struct Header: Decodable { let schemaVersion: Int }
        let decoder = AppJSON.decoder()
        guard let header = try? decoder.decode(Header.self, from: data) else {
            throw ReadError.unreadable("no schemaVersion")
        }
        guard header.schemaVersion == HazardScreeningPack.supportedSchemaVersion else {
            throw ReadError.unsupportedSchema(header.schemaVersion)
        }
        do {
            var pack = try decoder.decode(HazardScreeningPack.self, from: data)
            pack.id = UUID()
            pack.importedAt = Date()
            pack.sourceFileName = fileName
            return pack
        } catch {
            throw ReadError.unreadable(error.localizedDescription)
        }
    }

    static func read(contentsOf url: URL) throws -> HazardScreeningPack {
        try read(Data(contentsOf: url), fileName: url.lastPathComponent)
    }
}
