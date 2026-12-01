import Foundation

/// Turns the latest screening of a client's sites into physical-risk candidates for
/// the client's disclosure engagements (one per hazard and future scenario).
enum HazardScreeningDisclosureSource {
    static func candidates(for engagement: DisclosureEngagement, registry: ClientRegistryStore,
                           screening: HazardScreeningStore) -> [ScreeningEvidenceCandidate] {
        guard let clientID = engagement.clientID, let client = registry.client(clientID) else { return [] }
        let screened = client.sites.compactMap { screening.screening(forSite: $0.id) }
        return candidates(from: screened)
    }

    nonisolated static func candidates(from screened: [SiteScreening]) -> [ScreeningEvidenceCandidate] {
        guard !screened.isEmpty else { return [] }
        var result: [ScreeningEvidenceCandidate] = []
        for hazard in ScreenedHazard.allCases {
            guard let disclosed = physicalHazard(hazard) else { continue }
            let rows = screened.flatMap { site in site.indicators.filter { $0.indicator.hazard == hazard }.map { (site, $0) } }
            guard !rows.isEmpty else { continue }
            let horizons = Set(rows.flatMap { $0.1.cells.map(\.horizon) }).filter { !$0.isHistorical }.sorted()
            let sources = Array(Set(rows.map { "\($0.1.indicator.name): \($0.1.indicator.source)." })).sorted()
            for horizon in horizons {
                var high: [String] = []
                var medium: [String] = []
                var assessed = 0
                for site in screened {
                    let bands = site.indicators.filter { $0.indicator.hazard == hazard }
                        .compactMap { row in row.cells.first { $0.horizon == horizon }?.band }
                    guard let worst = bands.max(), worst != .noData else { continue }
                    assessed += 1
                    if worst == .high { high.append(site.site.site) }
                    if worst == .medium { medium.append(site.site.site) }
                }
                guard assessed > 0 else { continue }
                result.append(ScreeningEvidenceCandidate(
                    hazard: disclosed,
                    scenario: ScreeningHorizon.scenarioName(horizon.scenario),
                    horizon: String(horizon.year),
                    generatedAt: screened.map(\.generatedAt).max() ?? Date(),
                    providerName: screened.first?.providerName ?? "Hazard",
                    sitesAssessed: assessed,
                    highSites: high,
                    mediumSites: medium,
                    sources: sources))
            }
        }
        return result
    }

    nonisolated static func physicalHazard(_ hazard: ScreenedHazard) -> PhysicalHazard? {
        switch hazard {
        case .flood: return .flood
        case .heat: return .heat
        case .drought: return .drought
        case .waterStress: return .waterStress
        case .cyclone: return .cyclone
        case .wildfire: return .wildfire
        case .seaLevelRise: return .seaLevelRise
        case .other: return nil
        }
    }
}
