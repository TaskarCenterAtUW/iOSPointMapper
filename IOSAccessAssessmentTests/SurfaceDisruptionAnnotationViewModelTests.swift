//
//  SurfaceDisruptionAnnotationViewModelTests.swift
//  IOSAccessAssessmentTests
//

import CoreImage
import Testing
@testable import IOSAccessAssessment
import PointNMapShared

@MainActor
@Suite("Surface Disruption Annotation State")
struct SurfaceDisruptionAnnotationViewModelTests {
    @Test
    func regionsDefaultToGroupKeepAndAllScope() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])

        #expect(model.reviewMode == .sidewalk)
        #expect(model.reviewScope == .all)
        #expect(model.groupDecision == .keep)
        #expect(model.currentRegionID == "a")
        #expect(model.decisionSummary == .init(keptCount: 2, discardedCount: 0, exceptionCount: 0))
    }

    @Test
    func groupDiscardAppliesToEveryRegion() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])

        model.setGroupDecision(.discard)

        #expect(model.effectiveDecision(for: model.regions[0]) == .discard)
        #expect(model.effectiveDecision(for: model.regions[1]) == .discard)
        #expect(model.decisionSummary == .init(keptCount: 0, discardedCount: 2, exceptionCount: 0))
    }

    @Test
    func individualDecisionOverridesGroupAndCountsException() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])
        model.setGroupDecision(.discard)
        model.selectRegion(id: "b")

        model.setIndividualDecision(.keep)

        #expect(model.effectiveDecision(for: model.regions[0]) == .discard)
        #expect(model.effectiveDecision(for: model.regions[1]) == .keep)
        #expect(model.decisionSummary == .init(keptCount: 1, discardedCount: 1, exceptionCount: 1))
    }

    @Test
    func clearingIndividualDecisionRestoresGroupDecision() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [region(id: "a", area: 1)])
        model.setGroupDecision(.discard)
        model.setIndividualDecision(.keep)

        model.clearIndividualDecision()

        #expect(model.effectiveDecision(for: model.regions[0]) == .discard)
        #expect(model.decisionSummary.exceptionCount == 0)
    }

    @Test
    func matchingIndividualDecisionRemainsAnExplicitOverride() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [region(id: "a", area: 1)])

        model.setIndividualDecision(.keep)

        #expect(model.currentIndividualDecision == .keep)
        #expect(model.decisionSummary.exceptionCount == 0)
    }

    @Test
    func selectedRegionExposesAreaAndTracksOverrideState() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2.75)
        ])
        model.setReviewScope(.individual)
        model.selectRegion(id: "b")

        #expect(model.currentRegion?.areaSquareMeters == 2.75)
        #expect(model.currentIndividualDecision == nil)
        #expect(model.effectiveDecision(for: model.regions[1]) == .keep)

        model.setIndividualDecision(.discard)
        #expect(model.currentIndividualDecision == .discard)
        #expect(model.effectiveDecision(for: model.regions[1]) == .discard)

        model.clearIndividualDecision()
        #expect(model.currentIndividualDecision == nil)
        #expect(model.effectiveDecision(for: model.regions[1]) == .keep)
    }

    @Test
    func reviewModeAndScopePreserveSelectionAndDecisions() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])
        model.selectRegion(id: "b")
        model.setIndividualDecision(.discard)

        model.setReviewScope(.individual)
        model.setReviewMode(.disruptions)
        model.setReviewScope(.all)
        model.setReviewMode(.sidewalk)
        model.setReviewScope(.individual)

        #expect(model.currentRegionID == "b")
        #expect(model.currentRegion?.id == "b")
        #expect(model.effectiveDecision(for: model.regions[1]) == .discard)
    }

    @Test
    func replacingEquivalentRegionsPreservesDecisionsByID() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])
        model.selectRegion(id: "b")
        model.setIndividualDecision(.discard)

        model.setRegions([
            region(id: "a", area: 10),
            region(id: "b", area: 20)
        ])

        #expect(model.currentRegionID == "b")
        #expect(model.effectiveDecision(for: model.regions[1]) == .discard)
        #expect(model.acceptedAreaSquareMeters == 10)
    }

    @Test
    func replacingChangedRegionsDropsStaleDecisions() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1),
            region(id: "b", area: 2)
        ])
        model.selectRegion(id: "b")
        model.setIndividualDecision(.discard)

        model.setRegions([
            region(id: "a", area: 1),
            region(id: "c", area: 3)
        ])

        #expect(model.currentRegionID == "a")
        #expect(model.effectiveDecision(for: model.regions[1]) == .keep)
        #expect(model.decisionSummary.exceptionCount == 0)
    }

    @Test
    func acceptedAreaSumsOnlyEffectivelyKeptRegions() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "a", area: 1.25),
            region(id: "b", area: 2.5),
            region(id: "c", area: 4)
        ])
        model.selectRegion(id: "b")
        model.setIndividualDecision(.discard)

        #expect(model.acceptedAreaSquareMeters == 5.25)
    }

    @Test
    func emptyRegionsHaveZeroAcceptedAreaAndNoSelection() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [])

        #expect(model.currentRegionID == nil)
        #expect(model.currentRegion == nil)
        #expect(model.acceptedAreaSquareMeters == 0)
        #expect(model.decisionSummary == .init(keptCount: 0, discardedCount: 0, exceptionCount: 0))
    }

    @Test
    func areaDisplayConvertsCanonicalSquareMetersToPreferredUnit() {
        let squareFeetDisplay = makeSurfaceDisruptionAreaDisplay(
            areaSquareMeters: 1,
            areaUnitChoice: .squareFeet
        )
        let squareInchesDisplay = makeSurfaceDisruptionAreaDisplay(
            areaSquareMeters: 1,
            areaUnitChoice: .squareInches
        )

        #expect(abs(squareFeetDisplay.value - 10.763_910_416_7) < 0.000_001)
        #expect(squareFeetDisplay.symbol == UnitArea.squareFeet.symbol)
        #expect(squareFeetDisplay.unitName == AreaUnitChoice.squareFeet.displayName)
        #expect(abs(squareInchesDisplay.value - 1_550.003_100_006_2) < 0.000_001)
        #expect(squareInchesDisplay.symbol == UnitArea.squareInches.symbol)
        #expect(squareInchesDisplay.unitName == AreaUnitChoice.squareInches.displayName)
    }

    @Test
    func totalSelectedAreaDisplayTracksEffectiveDecisions() {
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "kept", area: 1),
            region(id: "discarded", area: 2)
        ])
        model.selectRegion(id: "discarded")
        model.setIndividualDecision(.discard)

        let initialDisplay = makeSurfaceDisruptionTotalAreaDisplay(
            acceptedAreaSquareMeters: model.acceptedAreaSquareMeters,
            areaUnitChoice: .squareFeet
        )
        #expect(abs(initialDisplay.value - 10.763_910_416_7) < 0.000_001)

        model.setIndividualDecision(.keep)
        let updatedDisplay = makeSurfaceDisruptionTotalAreaDisplay(
            acceptedAreaSquareMeters: model.acceptedAreaSquareMeters,
            areaUnitChoice: .squareFeet
        )
        #expect(abs(updatedDisplay.value - 32.291_731_250_1) < 0.000_001)
    }

    @Test
    func surfaceReviewEligibilityRequiresSidewalkSelectedAttributeAndAnalysis() {
        let sidewalk = featureClass(kind: .sidewalk)
        let curbRamp = featureClass(kind: .curbRamp)

        #expect(isSurfaceDisruptionReviewAvailable(
            featureClass: sidewalk,
            selectedAttributes: [.surfaceDisruptionArea],
            analysis: true
        ))
        #expect(!isSurfaceDisruptionReviewAvailable(
            featureClass: curbRamp,
            selectedAttributes: [.surfaceDisruptionArea],
            analysis: true
        ))
        #expect(!isSurfaceDisruptionReviewAvailable(
            featureClass: sidewalk,
            selectedAttributes: [],
            analysis: true
        ))
        #expect(!isSurfaceDisruptionReviewAvailable(
            featureClass: sidewalk,
            selectedAttributes: [.surfaceDisruptionArea],
            analysis: Optional<Bool>.none
        ))
    }

    private func region(id: String, area: Double) -> SurfaceDisruptionRegion {
        SurfaceDisruptionRegion(
            id: id,
            windowIndices: [],
            gridIndices: [],
            planeCenter: .zero,
            worldCenter: .zero,
            areaSquareMeters: area
        )
    }

    private func featureClass(kind: AccessibilityFeatureKind) -> AccessibilityFeatureClass {
        AccessibilityFeatureClass(
            id: kind.rawValue,
            name: kind.rawValue,
            kind: kind,
            grayscaleValue: 0,
            labelValue: 0,
            color: .black
        )
    }
}
