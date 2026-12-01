import Foundation

/// A site to screen: what a screening tool needs, nothing more.
nonisolated struct ScreeningSite: Hashable, Identifiable, Sendable {
    let id: String
    let client: String
    let name: String
    let latitude: Double
    let longitude: Double
}

/// The sites CSV that screening tools read (columns match tools/hazard_screening).
nonisolated enum ScreeningSiteExport {
    static let header = ["site_id", "client", "site", "latitude", "longitude"]

    static func csv(_ sites: [ScreeningSite]) -> String {
        CSVText.write(header: header, rows: sites.map { site in
            [site.id, site.client, site.name, coordinate(site.latitude), coordinate(site.longitude)]
        })
    }

    /// Six decimals (about 0.1 m) and a "." decimal separator whatever the locale.
    static func coordinate(_ value: Double) -> String {
        String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
