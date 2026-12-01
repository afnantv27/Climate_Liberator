import Foundation

/// Screening band for one value. Ordered so the worst band sorts highest.
nonisolated enum ScreeningBand: Int, Comparable, CaseIterable, Identifiable, Sendable {
    case noData, low, medium, high
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .noData: return "No data"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    static func < (lhs: ScreeningBand, rhs: ScreeningBand) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A scenario and year as they appear in packs, e.g. ("rcp8p5", 2050).
nonisolated struct ScreeningHorizon: Hashable, Comparable, Identifiable, Sendable {
    let scenario: String
    let year: Int

    var id: String { "\(scenario)-\(year)" }
    var isHistorical: Bool { scenario == "historical" }

    /// "Today (baseline)", "RCP 8.5 · 2050", "SSP5-8.5 · 2050".
    var title: String {
        isHistorical ? "Today (baseline)" : "\(Self.scenarioName(scenario)) · \(year)"
    }

    static func scenarioName(_ id: String) -> String {
        let lower = id.lowercased()
        if lower.hasPrefix("rcp"), lower.count >= 5 {
            let digits = lower.dropFirst(3).replacingOccurrences(of: "p", with: ".")
            return "RCP \(digits)"
        }
        if lower.hasPrefix("ssp"), lower.count == 6 {
            let d = Array(lower.dropFirst(3))
            return "SSP\(d[0])-\(d[1]).\(d[2])"
        }
        return id
    }

    /// Baseline first, then by year, then by scenario.
    static func < (lhs: ScreeningHorizon, rhs: ScreeningHorizon) -> Bool {
        if lhs.isHistorical != rhs.isHistorical { return lhs.isHistorical }
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        return lhs.scenario < rhs.scenario
    }
}

/// One indicator value at one site for one horizon, with its band.
nonisolated struct ScreeningCell: Hashable, Sendable {
    let horizon: ScreeningHorizon
    let value: Double?
    let band: ScreeningBand
    let modelCount: Int
}

/// One indicator at one site, across horizons.
nonisolated struct IndicatorScreening: Identifiable, Hashable, Sendable {
    let indicator: ScreeningIndicator
    /// Value and band per horizon, in horizon order.
    let cells: [ScreeningCell]

    var id: String { indicator.id }
    var worstBand: ScreeningBand { cells.map(\.band).max() ?? .noData }
    var baseline: ScreeningCell? { cells.first { $0.horizon.isHistorical } }
    /// The worst future cell, used for headlines.
    var worstFuture: ScreeningCell? { cells.filter { !$0.horizon.isHistorical }.max { $0.band < $1.band } }
}

/// Everything screened for one site.
nonisolated struct SiteScreening: Identifiable, Hashable, Sendable {
    let site: ScreenedSite
    let indicators: [IndicatorScreening]
    let generatedAt: Date
    let providerName: String

    var id: String { site.siteID }

    /// Worst band for a hazard across its indicators: today, and in any future horizon.
    func band(for hazard: ScreenedHazard, future: Bool) -> ScreeningBand {
        indicators.filter { $0.indicator.hazard == hazard }
            .compactMap { future ? $0.worstFuture?.band : $0.baseline?.band }
            .max() ?? .noData
    }

    var hazards: [ScreenedHazard] {
        ScreenedHazard.allCases.filter { hazard in indicators.contains { $0.indicator.hazard == hazard } }
    }
}

/// Pure functions that turn packs into bands and summaries. No UI, no I/O.
nonisolated enum HazardScreeningEngine {
    static func band(_ value: Double?, bands: ScreeningBands) -> ScreeningBand {
        guard let value, value.isFinite else { return .noData }
        if bands.higherIsWorse {
            if value >= bands.high { return .high }
            if value >= bands.medium { return .medium }
        } else {
            if value <= bands.high { return .high }
            if value <= bands.medium { return .medium }
        }
        return .low
    }

    static func horizons(in pack: HazardScreeningPack) -> [ScreeningHorizon] {
        let all = pack.sites.flatMap(\.readings).map { ScreeningHorizon(scenario: $0.scenario, year: $0.year) }
        return Array(Set(all)).sorted()
    }

    static func screening(of site: ScreenedSite, in pack: HazardScreeningPack) -> SiteScreening {
        let rows: [IndicatorScreening] = pack.indicators.compactMap { indicator in
            let readings = site.readings.filter { $0.indicatorID == indicator.id }
            guard !readings.isEmpty else { return nil }
            let cells = readings
                .map { reading in
                    ScreeningCell(horizon: ScreeningHorizon(scenario: reading.scenario, year: reading.year),
                                  value: reading.value,
                                  band: band(reading.value, bands: indicator.bands),
                                  modelCount: reading.modelCount)
                }
                .sorted { $0.horizon < $1.horizon }
            return IndicatorScreening(indicator: indicator, cells: cells)
        }
        return SiteScreening(site: site, indicators: rows, generatedAt: pack.generatedAt, providerName: pack.provider.name)
    }

    /// The most recent screening of each site across packs, keyed by site ID.
    static func latestBySite(_ packs: [HazardScreeningPack]) -> [String: SiteScreening] {
        var latest: [String: SiteScreening] = [:]
        for pack in packs.sorted(by: { $0.generatedAt < $1.generatedAt }) {
            for site in pack.sites { latest[site.siteID] = screening(of: site, in: pack) }
        }
        return latest
    }

    /// Plain-language value, e.g. "0.42 m" or "38 days/year".
    static func format(_ value: Double?, unit: String, locale: Locale = .current) -> String {
        guard let value, value.isFinite else { return "—" }
        let digits = abs(value) >= 10 ? 0 : (abs(value) >= 1 ? 1 : 2)
        let number = value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
        return unit.isEmpty ? number : "\(number) \(unit)"
    }
}
