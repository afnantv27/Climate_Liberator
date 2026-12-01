import Foundation

/// Client sites as hazard-screening input. Sites without coordinates can't be screened.
nonisolated enum ScreeningSiteSource {
    static func sites(of client: Client) -> [ScreeningSite] {
        client.sites.compactMap { site in
            guard let latitude = site.latitude, let longitude = site.longitude else { return nil }
            return ScreeningSite(id: site.id.uuidString, client: client.displayName, name: site.displayName,
                                 latitude: latitude, longitude: longitude)
        }
    }

    static func sites(of clients: [Client]) -> [ScreeningSite] {
        clients.flatMap { sites(of: $0) }
    }

    /// Count of sites that need coordinates before they can be screened.
    static func unlocatedCount(_ clients: [Client]) -> Int {
        clients.reduce(0) { $0 + $1.sites.filter { !$0.hasCoordinates }.count }
    }
}
