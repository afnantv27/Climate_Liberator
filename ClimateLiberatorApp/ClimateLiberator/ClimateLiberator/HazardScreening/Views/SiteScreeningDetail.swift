import SwiftUI

/// Every indicator for one site, by scenario, with the thresholds and sources used.
struct SiteScreeningDetail: View {
    let screening: SiteScreening

    private var horizons: [ScreeningHorizon] {
        Array(Set(screening.indicators.flatMap { $0.cells.map(\.horizon) })).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("Indicator")
                    ForEach(horizons) { Text($0.title) }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(DSStyle.subtle)
                ForEach(screening.indicators) { row in
                    GridRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(row.indicator.name, systemImage: row.indicator.hazard.systemImage).font(.callout)
                            Text(Self.thresholds(row.indicator)).font(.caption2).foregroundStyle(DSStyle.faint)
                        }
                        ForEach(horizons) { horizon in cell(row, horizon) }
                    }
                }
            }
            sources
        }
    }

    @ViewBuilder
    private func cell(_ row: IndicatorScreening, _ horizon: ScreeningHorizon) -> some View {
        if let cell = row.cells.first(where: { $0.horizon == horizon }) {
            HStack(spacing: 6) {
                Text(HazardScreeningEngine.format(cell.value, unit: row.indicator.unit)).monospacedDigit()
                HazardBandTag(band: cell.band)
            }
            .help(cell.modelCount > 1 ? "Median of \(cell.modelCount) climate models" : "")
        } else {
            Text("—").foregroundStyle(DSStyle.faint)
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Screened \(screening.generatedAt.formatted(date: .abbreviated, time: .omitted)) with \(screening.providerName).")
            ForEach(screening.indicators) { row in
                Text("\(row.indicator.name): \(row.indicator.source). \(row.indicator.caveat)")
            }
        }
        .font(.caption2)
        .foregroundStyle(DSStyle.faint)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// "Medium ≥ 0.1 m · High ≥ 0.5 m"
    static func thresholds(_ indicator: ScreeningIndicator) -> String {
        let sign = indicator.bands.higherIsWorse ? "≥" : "≤"
        let medium = HazardScreeningEngine.format(indicator.bands.medium, unit: indicator.unit)
        let high = HazardScreeningEngine.format(indicator.bands.high, unit: indicator.unit)
        return "Medium \(sign) \(medium) · High \(sign) \(high)"
    }
}
