import SwiftUI

/// The two parts of the Climate Risk workspace. Site screening (physrisk) is the
/// default; wildfire simulation (Cell2Fire) is kept as it was, in its own mode.
enum ClimateRiskMode: String, CaseIterable, Identifiable {
    case screening, wildfire

    var id: String { rawValue }
    var title: String {
        switch self {
        case .screening: return "Site Screening"
        case .wildfire: return "Wildfire Simulation"
        }
    }
}

/// Switches between the Climate Risk modes; shown in both so either can be left.
struct ClimateRiskModePicker: View {
    @Binding var mode: ClimateRiskMode

    var body: some View {
        Picker("Climate Risk", selection: $mode) {
            ForEach(ClimateRiskMode.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .accessibilityIdentifier("climateRisk.mode")
    }
}
