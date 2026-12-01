import Foundation

// The file a screening tool writes and the app imports (schema 1). The app never
// calls a hazard model directly: any tool that writes this format (physrisk today)
// can feed the views, the Clients workspace and IFRS S2 drafting.
// Format reference: docs/hazard-screening.md.

/// Hazards a screening indicator can describe. Unknown values decode as `.other`,
/// so a newer tool never makes an older app reject a pack.
nonisolated enum ScreenedHazard: String, Codable, CaseIterable, Identifiable, Sendable {
    case flood, heat, drought, waterStress, cyclone, wildfire, seaLevelRise, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .flood: return "Flood"
        case .heat: return "Heat"
        case .drought: return "Drought"
        case .waterStress: return "Water stress"
        case .cyclone: return "Cyclone"
        case .wildfire: return "Wildfire"
        case .seaLevelRise: return "Sea-level rise"
        case .other: return "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .flood: return "drop.triangle"
        case .heat: return "thermometer.sun"
        case .drought, .waterStress: return "sun.dust"
        case .cyclone: return "hurricane"
        case .wildfire: return "flame"
        case .seaLevelRise: return "water.waves"
        case .other: return "exclamationmark.triangle"
        }
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ScreenedHazard(rawValue: raw) ?? .other
    }
}

/// Value limits for the medium and high screening bands. Set in the tool's config,
/// carried in the pack, so the app shows the thresholds that were actually used.
nonisolated struct ScreeningBands: Codable, Hashable, Sendable {
    var medium: Double
    var high: Double
    /// False for indicators where a lower value is worse (e.g. flood protection level).
    var higherIsWorse = true

    init(medium: Double, high: Double, higherIsWorse: Bool = true) {
        self.medium = medium
        self.high = high
        self.higherIsWorse = higherIsWorse
    }

    private enum CodingKeys: String, CodingKey { case medium, high, higherIsWorse }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        medium = try c.decode(Double.self, forKey: .medium)
        high = try c.decode(Double.self, forKey: .high)
        higherIsWorse = try c.value(.higherIsWorse, default: true)
    }
}

/// One hazard indicator in a pack, with its source and caveats.
nonisolated struct ScreeningIndicator: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var hazard: ScreenedHazard
    var name: String
    var unit: String
    /// The return period or threshold the value was read at, e.g. 100 (years) or 35 (°C).
    var indexValue: Double?
    var indexName: String
    var bands: ScreeningBands
    var source: String
    var licence: String
    var caveat: String

    private enum CodingKeys: String, CodingKey {
        case id, hazard, name, unit, indexValue, indexName, bands, source, licence, caveat
    }

    init(id: String, hazard: ScreenedHazard, name: String, unit: String, indexValue: Double? = nil,
         indexName: String = "", bands: ScreeningBands, source: String = "", licence: String = "", caveat: String = "") {
        self.id = id
        self.hazard = hazard
        self.name = name
        self.unit = unit
        self.indexValue = indexValue
        self.indexName = indexName
        self.bands = bands
        self.source = source
        self.licence = licence
        self.caveat = caveat
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        hazard = try c.value(.hazard, default: .other)
        name = try c.value(.name, default: id)
        unit = try c.value(.unit, default: "")
        indexValue = try c.decodeIfPresent(Double.self, forKey: .indexValue)
        indexName = try c.value(.indexName, default: "")
        bands = try c.decode(ScreeningBands.self, forKey: .bands)
        source = try c.value(.source, default: "")
        licence = try c.value(.licence, default: "")
        caveat = try c.value(.caveat, default: "")
    }
}

/// One indicator value at one site for one scenario and year. `value` is nil when
/// the data set had no value there (outside coverage, or the data set was missing).
nonisolated struct ScreeningReading: Codable, Hashable, Sendable {
    var indicatorID: String
    var scenario: String
    var year: Int
    var value: Double?
    var indexUsed: Double?
    /// Climate models behind the value (median across models where more than one).
    var modelCount: Int

    init(indicatorID: String, scenario: String, year: Int, value: Double?, indexUsed: Double? = nil, modelCount: Int = 1) {
        self.indicatorID = indicatorID
        self.scenario = scenario
        self.year = year
        self.value = value
        self.indexUsed = indexUsed
        self.modelCount = modelCount
    }

    private enum CodingKeys: String, CodingKey { case indicatorID, scenario, year, value, indexUsed, modelCount }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        indicatorID = try c.decode(String.self, forKey: .indicatorID)
        scenario = try c.decode(String.self, forKey: .scenario)
        year = try c.decode(Int.self, forKey: .year)
        value = try c.decodeIfPresent(Double.self, forKey: .value)
        indexUsed = try c.decodeIfPresent(Double.self, forKey: .indexUsed)
        modelCount = try c.value(.modelCount, default: value == nil ? 0 : 1)
    }
}

/// A screened site. `siteID` is the Clients site UUID for sites exported by the app.
nonisolated struct ScreenedSite: Codable, Hashable, Identifiable, Sendable {
    var siteID: String
    var client: String
    var site: String
    var latitude: Double
    var longitude: Double
    var readings: [ScreeningReading]

    var id: String { siteID }

    init(siteID: String, client: String = "", site: String, latitude: Double, longitude: Double, readings: [ScreeningReading]) {
        self.siteID = siteID
        self.client = client
        self.site = site
        self.latitude = latitude
        self.longitude = longitude
        self.readings = readings
    }

    private enum CodingKeys: String, CodingKey { case siteID, client, site, latitude, longitude, readings }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        siteID = try c.decode(String.self, forKey: .siteID)
        client = try c.value(.client, default: "")
        site = try c.value(.site, default: siteID)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        readings = try c.value(.readings, default: [])
    }
}

nonisolated struct ScreeningProviderInfo: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var version: String
}

/// A complete screening result: which tool, which indicators, which sites.
nonisolated struct HazardScreeningPack: Codable, Hashable, Identifiable, Sendable {
    static let supportedSchemaVersion = 1

    /// Assigned by the app when the pack is imported.
    var id = UUID()
    var schemaVersion: Int
    var generatedAt: Date
    var provider: ScreeningProviderInfo
    var indicators: [ScreeningIndicator]
    var sites: [ScreenedSite]
    var warnings: [String]
    var importedAt: Date?
    var sourceFileName: String

    init(schemaVersion: Int = HazardScreeningPack.supportedSchemaVersion, generatedAt: Date, provider: ScreeningProviderInfo,
         indicators: [ScreeningIndicator], sites: [ScreenedSite], warnings: [String] = [], sourceFileName: String = "") {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.provider = provider
        self.indicators = indicators
        self.sites = sites
        self.warnings = warnings
        self.sourceFileName = sourceFileName
    }

    var title: String { "\(provider.name) screening · \(sites.count) site\(sites.count == 1 ? "" : "s")" }

    func indicator(_ id: String) -> ScreeningIndicator? { indicators.first { $0.id == id } }

    private enum CodingKeys: String, CodingKey {
        case id, schemaVersion, generatedAt, provider, indicators, sites, warnings, importedAt, sourceFileName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, default: UUID())
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        generatedAt = try c.decode(Date.self, forKey: .generatedAt)
        provider = try c.decode(ScreeningProviderInfo.self, forKey: .provider)
        indicators = try c.value(.indicators, default: [])
        sites = try c.value(.sites, default: [])
        warnings = try c.value(.warnings, default: [])
        importedAt = try c.decodeIfPresent(Date.self, forKey: .importedAt)
        sourceFileName = try c.value(.sourceFileName, default: "")
    }
}
