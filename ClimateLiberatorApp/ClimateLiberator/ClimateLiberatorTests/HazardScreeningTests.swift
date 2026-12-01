import XCTest
@testable import ClimateLiberator

/// Hazard screening: pack format, bands, horizons, site export, store, and the
/// bridge to IFRS S2 physical-risk assessments.
@MainActor
final class HazardScreeningTests: XCTestCase {

    private let siteID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!

    /// Shaped exactly like tools/hazard_screening/screen_sites.py output (trimmed).
    private var packJSON: String { """
    {
     "schemaVersion": 1,
     "generatedAt": "2026-11-22T06:30:26Z",
     "provider": {"id": "physrisk", "name": "OS-Climate physrisk", "version": "1.11.1"},
     "indicators": [
      {"id": "flood.riverine.depth_rp100", "hazard": "flood", "name": "Riverine flood depth, 1-in-100-year",
       "unit": "m", "indexValue": 100, "indexName": "return period (years)", "bands": {"medium": 0.1, "high": 0.5},
       "source": "WRI Aqueduct Floods v2 (2020), via OS-Climate physrisk", "licence": "CC BY 4.0", "caveat": "Unprotected."},
      {"id": "heat.days_tasmax_above_35c", "hazard": "heat", "name": "Days above 35 °C", "unit": "days/year",
       "indexValue": 35, "indexName": "threshold (°C)", "bands": {"medium": 30, "high": 90},
       "source": "NEX-GDDP-CMIP6", "licence": "CC", "caveat": ""},
      {"id": "future.thing", "hazard": "landslide", "name": "Something new", "unit": "", "bands": {"medium": 1, "high": 2}}
     ],
     "sites": [
      {"siteID": "\(siteID.uuidString)", "client": "Example Precision Moulders", "site": "Injection moulding shop",
       "latitude": 13.098, "longitude": 80.162,
       "readings": [
        {"indicatorID": "flood.riverine.depth_rp100", "scenario": "historical", "year": 1980, "value": 0.05, "indexUsed": 100.0, "modelCount": 1},
        {"indicatorID": "flood.riverine.depth_rp100", "scenario": "rcp8p5", "year": 2050, "value": 0.6, "indexUsed": 100.0, "modelCount": 5},
        {"indicatorID": "flood.riverine.depth_rp100", "scenario": "rcp4p5", "year": 2050, "value": 0.2, "indexUsed": 100.0, "modelCount": 5},
        {"indicatorID": "heat.days_tasmax_above_35c", "scenario": "historical", "year": 2005, "value": 40, "indexUsed": 35.0, "modelCount": 1},
        {"indicatorID": "heat.days_tasmax_above_35c", "scenario": "ssp585", "year": 2050, "value": null, "indexUsed": null, "modelCount": 0}
       ]}
     ],
     "warnings": ["Skipped Tool room: no valid coordinates."]
    }
    """ }

    private func pack(generatedAt: String = "2026-11-22T06:30:26Z") throws -> HazardScreeningPack {
        let json = packJSON.replacingOccurrences(of: "2026-11-22T06:30:26Z", with: generatedAt)
        return try HazardScreeningPackReader.read(Data(json.utf8), fileName: "pack.json")
    }

    // MARK: Pack format

    func testReadsToolOutputAndToleratesUnknownHazards() throws {
        let pack = try pack()
        XCTAssertEqual(pack.provider.version, "1.11.1")
        XCTAssertEqual(pack.indicators.count, 3)
        XCTAssertEqual(pack.indicators.last?.hazard, .other)
        XCTAssertEqual(pack.sites.first?.readings.count, 5)
        XCTAssertNil(pack.sites.first?.readings.last?.value)
        XCTAssertEqual(pack.sourceFileName, "pack.json")
        XCTAssertNotNil(pack.importedAt)
    }

    func testRejectsOtherSchemaVersions() {
        let json = packJSON.replacingOccurrences(of: "\"schemaVersion\": 1", with: "\"schemaVersion\": 2")
        XCTAssertThrowsError(try HazardScreeningPackReader.read(Data(json.utf8))) { error in
            XCTAssertEqual(error as? HazardScreeningPackReader.ReadError, .unsupportedSchema(2))
        }
        XCTAssertThrowsError(try HazardScreeningPackReader.read(Data("{}".utf8)))
    }

    func testSavedPackRoundTrips() throws {
        var original = try pack()
        original.importedAt = Date(timeIntervalSince1970: 1_800_000_000)  // whole seconds, as ISO 8601 saves them
        let data = try AppJSON.encoder().encode(original)
        XCTAssertEqual(try AppJSON.decoder().decode(HazardScreeningPack.self, from: data), original)
    }

    // MARK: Engine

    func testBandsUseThresholdsInBothDirections() {
        let rising = ScreeningBands(medium: 0.1, high: 0.5)
        XCTAssertEqual(HazardScreeningEngine.band(nil, bands: rising), .noData)
        XCTAssertEqual(HazardScreeningEngine.band(.nan, bands: rising), .noData)
        XCTAssertEqual(HazardScreeningEngine.band(0.05, bands: rising), .low)
        XCTAssertEqual(HazardScreeningEngine.band(0.1, bands: rising), .medium)
        XCTAssertEqual(HazardScreeningEngine.band(0.5, bands: rising), .high)
        let falling = ScreeningBands(medium: 50, high: 10, higherIsWorse: false)
        XCTAssertEqual(HazardScreeningEngine.band(100, bands: falling), .low)
        XCTAssertEqual(HazardScreeningEngine.band(20, bands: falling), .medium)
        XCTAssertEqual(HazardScreeningEngine.band(5, bands: falling), .high)
    }

    func testHorizonNamesAndOrder() {
        XCTAssertEqual(ScreeningHorizon.scenarioName("rcp8p5"), "RCP 8.5")
        XCTAssertEqual(ScreeningHorizon.scenarioName("rcp4p5"), "RCP 4.5")
        XCTAssertEqual(ScreeningHorizon.scenarioName("ssp585"), "SSP5-8.5")
        XCTAssertEqual(ScreeningHorizon.scenarioName("custom"), "custom")
        let sorted = [ScreeningHorizon(scenario: "rcp8p5", year: 2050), ScreeningHorizon(scenario: "historical", year: 2005),
                      ScreeningHorizon(scenario: "rcp4p5", year: 2030)].sorted()
        XCTAssertEqual(sorted.map(\.scenario), ["historical", "rcp4p5", "rcp8p5"])
        XCTAssertEqual(sorted.first?.title, "Today (baseline)")
    }

    func testSiteScreeningSummarisesHazards() throws {
        let pack = try pack()
        let screening = HazardScreeningEngine.screening(of: pack.sites[0], in: pack)
        XCTAssertEqual(screening.hazards, [.flood, .heat])
        XCTAssertEqual(screening.band(for: .flood, future: false), .low)
        XCTAssertEqual(screening.band(for: .flood, future: true), .high)
        XCTAssertEqual(screening.band(for: .heat, future: false), .medium)
        XCTAssertEqual(screening.band(for: .heat, future: true), .noData)
        XCTAssertEqual(screening.indicators.first?.cells.map(\.horizon.scenario), ["historical", "rcp4p5", "rcp8p5"])
    }

    func testLatestScreeningPerSiteWins() throws {
        var older = try pack(generatedAt: "2026-01-01T00:00:00Z")
        older.provider.name = "Older tool"
        let newer = try pack()
        let latest = HazardScreeningEngine.latestBySite([newer, older])
        XCTAssertEqual(latest[siteID.uuidString]?.providerName, "OS-Climate physrisk")
    }

    func testFormatting() {
        let posix = Locale(identifier: "en_US_POSIX")
        XCTAssertEqual(HazardScreeningEngine.format(nil, unit: "m"), "—")
        XCTAssertEqual(HazardScreeningEngine.format(0.4234, unit: "m", locale: posix), "0.42 m")
        XCTAssertEqual(HazardScreeningEngine.format(38.4, unit: "days/year", locale: posix), "38 days/year")
    }

    // MARK: Site export

    func testExportsOnlyLocatedSitesAsToolCSV() {
        var client = Client(name: "Example Polymer Recyclers")
        var located = Site(name: "Re-pelletising, line 1")
        located.id = siteID
        located.latitude = 12.7409
        located.longitude = 77.8253
        client.sites = [located, Site(name: "Tool room")]
        let sites = ScreeningSiteSource.sites(of: client)
        XCTAssertEqual(sites.count, 1)
        XCTAssertEqual(ScreeningSiteSource.unlocatedCount([client]), 1)
        let csv = ScreeningSiteExport.csv(sites)
        XCTAssertEqual(csv, "site_id,client,site,latitude,longitude\n\(siteID.uuidString),Example Polymer Recyclers,\"Re-pelletising, line 1\",12.740900,77.825300\n")
    }

    // MARK: Store

    func testStoreKeepsNewResultsUnsavedUntilSaved() throws {
        let store = HazardScreeningStore(loadFromDisk: false, defaults: UserDefaults(suiteName: "HazardScreeningTests-\(UUID())")!)
        let pack = try pack()
        store.add(pack)
        XCTAssertTrue(store.isUnsaved(pack.id))
        XCTAssertEqual(store.unsavedItemNames, [pack.title])
        XCTAssertNotNil(store.screening(forSite: siteID))
        XCTAssertTrue(store.saveAllUnsavedWork())
        XCTAssertTrue(store.unsavedItemNames.isEmpty)
        store.remove(pack.id)
        XCTAssertNil(store.screening(forSite: siteID))
    }

    func testImportReportsUnreadableFiles() throws {
        let store = HazardScreeningStore(loadFromDisk: false, defaults: UserDefaults(suiteName: "HazardScreeningTests-\(UUID())")!)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("not-a-pack-\(UUID()).json")
        try Data("[1, 2]".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        store.importPack(from: url)
        XCTAssertTrue(store.packs.isEmpty)
        XCTAssertTrue(store.statusMessage.contains("Could not import"))
    }

    func testScriptProviderExplainsMissingSetup() {
        let provider = ScriptScreeningProvider(toolFolder: FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID())"))
        XCTAssertNotNil(provider.unavailableReason)
    }

    // MARK: Disclosure bridge

    func testCandidatesListHighAndMediumSitesPerScenario() throws {
        let pack = try pack()
        let screening = HazardScreeningEngine.screening(of: pack.sites[0], in: pack)
        let candidates = HazardScreeningDisclosureSource.candidates(from: [screening])
        let flood = candidates.filter { $0.hazard == .flood }
        XCTAssertEqual(flood.map(\.scenario), ["RCP 4.5", "RCP 8.5"])
        XCTAssertEqual(flood.first?.mediumSites, ["Injection moulding shop"])
        XCTAssertEqual(flood.last?.highSites, ["Injection moulding shop"])
        // Heat has no future value, so no heat candidate.
        XCTAssertFalse(candidates.contains { $0.hazard == .heat })
        XCTAssertTrue(flood.last?.notes.contains("not loss estimates") ?? false)
    }

    func testCandidateStartsAssessmentWithEvidence() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ScreeningDisclosure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DisclosureStore(locations: DisclosureDataLocations(root: root.appendingPathComponent("Data"),
                                                                       exportsDirectory: root.appendingPathComponent("Exports")))
        let id = store.createEngagement(companyName: "Moulding Co", fiscalYearStart: 2025, frameworks: [.ifrsS2],
                                        isListed: false, marketCapRank: nil, sector: .manufacturing).id
        let pack = try pack()
        let candidate = try XCTUnwrap(HazardScreeningDisclosureSource.candidates(from: [HazardScreeningEngine.screening(of: pack.sites[0], in: pack)]).last)
        store.addPhysicalRisk(from: candidate, in: id)
        let engagement = try XCTUnwrap(store.engagement(id))
        let risk = try XCTUnwrap(engagement.physicalRisks.first)
        XCTAssertEqual(risk.hazard, .flood)
        XCTAssertEqual(risk.scenario, "RCP 8.5")
        XCTAssertEqual(risk.horizon, "2050")
        XCTAssertEqual(risk.assetsAssessed, 1)
        XCTAssertNil(risk.valueAssessedCrore)
        XCTAssertEqual(engagement.evidence.first { $0.id == risk.evidenceID }?.kind, .report)
    }
}
