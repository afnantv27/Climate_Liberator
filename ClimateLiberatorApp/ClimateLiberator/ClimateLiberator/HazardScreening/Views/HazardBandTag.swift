import SwiftUI

extension ScreeningBand {
    var color: Color {
        switch self {
        case .noData: return DSStyle.faint
        case .low: return DSStyle.good
        case .medium: return DSStyle.warning
        case .high: return DSStyle.bad
        }
    }
}

/// A coloured band label, optionally prefixed, e.g. "Flood 2050 · High".
struct HazardBandTag: View {
    let band: ScreeningBand
    var prefix = ""

    var body: some View {
        DSTag(text: prefix.isEmpty ? band.title : "\(prefix) · \(band.title)", color: band.color)
            .accessibilityLabel(prefix.isEmpty ? band.title : "\(prefix): \(band.title)")
    }
}

/// Flood and heat at a glance for one site: today, and the worst 2050 scenario.
struct SiteHazardSummaryTags: View {
    let screening: SiteScreening

    var body: some View {
        HStack(spacing: 6) {
            ForEach(screening.hazards) { hazard in
                HStack(spacing: 3) {
                    Image(systemName: hazard.systemImage).font(.caption2).foregroundStyle(DSStyle.subtle)
                    HazardBandTag(band: screening.band(for: hazard, future: false))
                    Image(systemName: "arrow.right").font(.caption2).foregroundStyle(DSStyle.faint)
                    HazardBandTag(band: screening.band(for: hazard, future: true))
                }
                .help("\(hazard.title): today → worst future scenario")
            }
        }
    }
}
