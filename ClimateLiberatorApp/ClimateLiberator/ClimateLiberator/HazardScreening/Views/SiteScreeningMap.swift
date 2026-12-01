import SwiftUI
import MapKit

/// Client sites on a map, coloured by their worst future band across hazards.
struct SiteScreeningMap: View {
    let sites: [ScreeningSite]
    let latest: [String: SiteScreening]

    var body: some View {
        Map(initialPosition: .automatic) {
            ForEach(sites) { site in
                Marker(site.name, systemImage: "building.2",
                       coordinate: CLLocationCoordinate2D(latitude: site.latitude, longitude: site.longitude))
                    .tint(band(site).color)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .bottomLeading) { legend.padding(8) }
    }

    private func band(_ site: ScreeningSite) -> ScreeningBand {
        guard let screening = latest[site.id] else { return .noData }
        return screening.hazards.map { screening.band(for: $0, future: true) }.max() ?? .noData
    }

    private var legend: some View {
        HStack(spacing: 6) {
            ForEach([ScreeningBand.high, .medium, .low, .noData]) { HazardBandTag(band: $0) }
            Text("worst future band").font(.caption2).foregroundStyle(DSStyle.subtle)
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}
