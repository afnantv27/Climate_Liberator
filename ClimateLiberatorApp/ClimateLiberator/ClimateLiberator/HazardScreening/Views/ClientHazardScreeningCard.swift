import SwiftUI

/// Flood and heat screening for one client's sites, in the client's detail page.
struct ClientHazardScreeningCard: View {
    @ObservedObject var store: HazardScreeningStore
    let client: Client
    let accent: Color

    @State private var expandedSiteID: UUID?

    var body: some View {
        DSCard("Hazard Screening",
               subtitle: "Flood and heat indicators for each site with coordinates, today and in 2050. A screen to flag sites for closer study, not a loss estimate.") {
            HazardScreeningActions(store: store, sites: ScreeningSiteSource.sites(of: client), accent: accent)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                if client.sites.isEmpty {
                    Text("Add the client's sites with coordinates to screen them.").foregroundStyle(DSStyle.subtle)
                }
                ForEach(client.sites) { site in row(site) }
                if !store.statusMessage.isEmpty {
                    Text(store.statusMessage).font(.caption).foregroundStyle(DSStyle.subtle)
                }
            }
        }
    }

    private func row(_ site: Site) -> some View {
        let screening = store.screening(forSite: site.id)
        let expanded = expandedSiteID == site.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: site.kind.systemImage).foregroundStyle(DSStyle.subtle)
                Text(site.displayName).lineLimit(1)
                Spacer(minLength: 8)
                if let screening {
                    SiteHazardSummaryTags(screening: screening)
                    Button {
                        expandedSiteID = expanded ? nil : site.id
                    } label: {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .help(expanded ? "Hide details" : "Show indicators and sources")
                } else {
                    Text(site.hasCoordinates ? "Not screened" : "Needs coordinates")
                        .font(.caption).foregroundStyle(DSStyle.faint)
                }
            }
            if expanded, let screening {
                SiteScreeningDetail(screening: screening)
                    .padding(.leading, 26)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(DSStyle.rowFill))
    }
}
