# Site hazard screening

Flood and heat screening for client sites, built on OS-Climate physrisk
(Apache-2.0). Screening flags sites for closer study; it is not loss modelling.

## How it fits together

```
Clients sites ──► ScreeningSiteSource ──► sites.csv ──► tools/hazard_screening (Python, physrisk)
                                                               │
HazardScreeningStore ◄── HazardScreeningPackReader ◄── pack.json (schema 1)
      │
      ├─► Climate Risk › Site Screening (map, all sites, results), Clients › client › Hazard Screening card
      └─► HazardScreeningDisclosureSource ──► Report › Risks › From Screening (IFRS S2 29(c) draft)
```

| Part | Folder | Role |
|---|---|---|
| Pack format | `HazardScreening/Core` | Codable schema 1; tolerant of new fields and unknown hazards |
| Engine | `HazardScreening/Engine` | Bands, horizons, latest result per site, sites CSV. Pure, unit-tested |
| Providers | `HazardScreening/Runner` | `HazardScreeningProvider` protocol; `ScriptScreeningProvider` installs and runs the Python tool (`ToolProcess`); `HazardScreeningPackReader` imports files |
| Store | `HazardScreening/Store` | Packs in memory until saved (`AppData/HazardScreening/`), quit prompt, tool-folder setting |
| Views | `HazardScreening/Views` | Site Screening page and map, client card, site detail, tool install/settings |
| Bridges | `Platform/Integration` | Client sites → screening input; screenings → Disclosure candidates |
| Navigation | `Platform/Navigation/ClimateRiskMode.swift` | Climate Risk opens on Site Screening; Wildfire Simulation (Cell2Fire) is a separate, unchanged mode |
| Tool | `tools/hazard_screening` | physrisk access, indicator config, tests (see its README) |

Only `tools/hazard_screening/screen_sites.py` knows about physrisk. Swift code
knows only the pack format.

## Pack format (schema 1)

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-11-22T06:30:26Z",
  "provider": {"id": "physrisk", "name": "OS-Climate physrisk", "version": "1.11.1"},
  "indicators": [{"id": "flood.riverine.depth_rp100", "hazard": "flood", "name": "…", "unit": "m",
                  "indexValue": 100, "indexName": "return period (years)",
                  "bands": {"medium": 0.1, "high": 0.5}, "source": "…", "licence": "…", "caveat": "…"}],
  "sites": [{"siteID": "<Clients site UUID>", "client": "…", "site": "…", "latitude": 13.1, "longitude": 80.2,
             "readings": [{"indicatorID": "flood.riverine.depth_rp100", "scenario": "rcp8p5", "year": 2050,
                           "value": 0.6, "indexUsed": 100, "modelCount": 5}]}],
  "warnings": []
}
```

- `hazard`: flood, heat, drought, waterStress, cyclone, wildfire, seaLevelRise; anything else shows as Other.
- `scenario`: `historical`, `rcpXpY` or `sspXYZ`; other ids are shown as written.
- `value`: null when there is no data. `bands.higherIsWorse` defaults to true.
- A breaking change needs `schemaVersion: 2` and a reader update; adding fields does not.

## Maintaining

- Indicators, scenarios, thresholds: `tools/hazard_screening/screening_config.json`. No Swift change.
- physrisk upgrade: see the tool README (pin, rerun setup, tests, compare packs).
- Another tool: write schema 1 and import it, or add a `HazardScreeningProvider` and offer it in `HazardScreeningActions`.

## Assessment: physrisk as a replacement for Cell2Fire

physrisk is a hazard-indicator and vulnerability library. Cell2Fire is a
wildfire-spread simulator. They do different jobs, so physrisk replaces the
*site screening role* only.

| Capability | Cell2Fire stack today | physrisk screening |
|---|---|---|
| Flood (riverine, coastal) at sites | No | Yes: WRI Aqueduct, 2030/2050/2080 |
| Heat (temperature, WBGT, degree days) | No | Yes: NEX-GDDP-CMIP6, to 2080 |
| Water stress, drought, subsidence | No | Available in physrisk, not configured yet |
| Wildfire hazard | Yes: spread simulation | **No open data** (physrisk fire sets are commercial) |
| Fire spread, rate of spread, burn maps, KMZ | Yes | No |
| Earth Engine input prep, scenario library for fire runs | Yes | No |
| Modelled loss (damage curves → GUL / insured loss) | Yes, wildfire via PerilCore | Not used; physrisk has damage functions for some asset types (not wired) |
| Simulation evidence packages → IFRS S2 with loss figures | Yes | Bands per site only; asset values entered by hand |
| Building-level India wildfire linking | Yes | No (sites only, ~1 km / 25 km grids) |
| Offline use | Yes | No: reads the public S3 bucket |

**Lost if Cell2Fire is removed:** wildfire hazard of any kind, fire simulation
and its outputs, the wildfire loss chain, and simulation evidence for IFRS S2.

**Preserved regardless:** client sites and coordinates, the IFRS S2 physical-risk
assessments and drafting (`PhysicalRiskAssessment`, `PhysicalRiskDrafting`), the
peril-agnostic `PerilCore` protocols, and saved engagements that reference past
simulation evidence (stored as evidence items, not live links).

**Validation status (22 Nov 2026):** pipeline tested end to end against a
synthetic store with the bucket's layout. Real-data access not yet confirmed:
the bucket was unreachable from the build sandbox. Run the tool on the example
sites on a Mac with internet before removing anything.
