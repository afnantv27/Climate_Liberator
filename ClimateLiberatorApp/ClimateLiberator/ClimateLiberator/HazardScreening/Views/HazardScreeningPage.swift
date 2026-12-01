import SwiftUI

/// The Site Screening mode of the Climate Risk workspace.
struct HazardScreeningPage<Accessory: View>: View {
    @ObservedObject var store: HazardScreeningStore
    let clients: [Client]
    let accent: Color
    let openClient: (UUID) -> Void
    @ViewBuilder let accessory: () -> Accessory

    var body: some View {
        WorkspacePage(title: "Climate Risk",
                      subtitle: "Flood and heat screening for client sites with OS-Climate physrisk, today and in 2050.",
                      status: store.statusMessage) {
            accessory()
        } content: {
            HazardScreeningPortfolioView(store: store, clients: clients, accent: accent, openClient: openClient)
        }
    }
}
