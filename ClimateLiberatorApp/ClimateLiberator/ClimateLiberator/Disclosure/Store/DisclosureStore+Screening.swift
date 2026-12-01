import Foundation

extension DisclosureStore {
    /// Adds a site hazard screening as evidence and starts an assessment from it.
    /// Screening gives bands per site, not values, so asset values are left for the user.
    func addPhysicalRisk(from candidate: ScreeningEvidenceCandidate, in id: UUID) {
        var item = EvidenceItem(title: candidate.title, kind: .report)
        item.period = DisclosureFormat.date(candidate.generatedAt)
        item.externalReference = candidate.id
        item.notes = (["Sources:"] + candidate.sources).joined(separator: " ")
        let evidenceID = addEvidence(item, in: id)
        var risk = PhysicalRiskAssessment()
        risk.hazard = candidate.hazard
        risk.scenario = candidate.scenario
        risk.horizon = candidate.horizon
        risk.assetsAssessed = candidate.sitesAssessed
        risk.evidenceID = evidenceID
        risk.notes = candidate.notes
        upsertPhysicalRisk(risk, in: id)
    }
}
