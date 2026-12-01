import SwiftUI

/// Every client site's flood and heat bands, and the screening packs behind them.
struct HazardScreeningPortfolioView: View {
    @ObservedObject var store: HazardScreeningStore
    let clients: [Client]
    let accent: Color
    let openClient: (UUID) -> Void

    @State private var expandedSiteID: UUID?
    @State private var confirmingRemoval: HazardScreeningPack?

    private var sites: [ScreeningSite] { ScreeningSiteSource.sites(of: clients) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                sitesCard
                packsCard
            }
            .padding(.bottom, 16)
        }
        .confirmationDialog("Remove this screening?", isPresented: Binding(
            get: { confirmingRemoval != nil }, set: { if !$0 { confirmingRemoval = nil } }
        ), presenting: confirmingRemoval) { pack in
            Button(store.folder.exists(pack.id) ? "Move to Trash" : "Discard", role: .destructive) { store.remove(pack.id) }
        } message: { pack in
            Text("\(pack.title), \(pack.generatedAt.formatted(date: .abbreviated, time: .shortened)). Sites fall back to earlier screenings, if any.")
        }
    }

    // MARK: Sites

    private var sitesCard: some View {
        let unlocated = ScreeningSiteSource.unlocatedCount(clients)
        let screened = sites.filter { store.latestBySite[$0.id] != nil }.count
        return DSCard("Site Hazard Screening",
                      subtitle: "\(screened) of \(sites.count) located sites screened" + (unlocated > 0 ? "; \(unlocated) site(s) need coordinates." : ".") + " Bands use the thresholds in the screening tool's config.") {
            HazardScreeningActions(store: store, sites: sites, accent: accent)
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                if clients.isEmpty {
                    Text("Add clients and their sites in Clients first.").foregroundStyle(DSStyle.subtle)
                }
                if !sites.isEmpty {
                    SiteScreeningMap(sites: sites, latest: store.latestBySite)
                }
                ForEach(clients.filter { !$0.sites.isEmpty }) { client in
                    clientSection(client)
                }
            }
        }
    }

    private func clientSection(_ client: Client) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { openClient(client.id) } label: {
                Text(client.displayName).font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .help("Open the client")
            ForEach(client.sites) { site in siteRow(site) }
        }
    }

    private func siteRow(_ site: Site) -> some View {
        let screening = store.screening(forSite: site.id)
        let expanded = expandedSiteID == site.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(site.displayName).lineLimit(1)
                Text(site.placeLabel).font(.caption).foregroundStyle(DSStyle.faint).lineLimit(1)
                Spacer(minLength: 8)
                if let screening {
                    SiteHazardSummaryTags(screening: screening)
                    Button { expandedSiteID = expanded ? nil : site.id } label: {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(.borderless)
                } else {
                    Text(site.hasCoordinates ? "Not screened" : "Needs coordinates").font(.caption).foregroundStyle(DSStyle.faint)
                }
            }
            if expanded, let screening { SiteScreeningDetail(screening: screening) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(DSStyle.rowFill))
    }

    // MARK: Packs

    private var packsCard: some View {
        DSCard("Screening Results",
               subtitle: "Each run or imported pack. The newest result for a site is the one shown. Unsaved results are lost on quit unless you save them.") {
            VStack(alignment: .leading, spacing: 8) {
                if store.packs.isEmpty {
                    Text("No screenings yet.").foregroundStyle(DSStyle.subtle)
                }
                ForEach(store.packs) { pack in packRow(pack) }
            }
        }
    }

    private func packRow(_ pack: HazardScreeningPack) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(pack.title)
                    if store.isUnsaved(pack.id) { DSTag(text: "Unsaved", color: DSStyle.warning) }
                }
                Text("\(pack.generatedAt.formatted(date: .abbreviated, time: .shortened)) · \(pack.provider.name) \(pack.provider.version)" + (pack.sourceFileName.isEmpty ? "" : " · \(pack.sourceFileName)"))
                    .font(.caption).foregroundStyle(DSStyle.faint)
                ForEach(pack.warnings.prefix(3), id: \.self) { warning in
                    Text(warning).font(.caption2).foregroundStyle(DSStyle.warning).lineLimit(2)
                }
                if pack.warnings.count > 3 {
                    Text("+\(pack.warnings.count - 3) more warnings").font(.caption2).foregroundStyle(DSStyle.faint)
                }
            }
            Spacer()
            Button("Save") { store.save(pack.id) }.disabled(!store.isUnsaved(pack.id))
            Button { confirmingRemoval = pack } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(DSStyle.rowFill))
    }
}
