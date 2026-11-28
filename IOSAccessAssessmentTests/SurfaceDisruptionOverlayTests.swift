//
//  SurfaceDisruptionOverlayTests.swift
//  IOSAccessAssessmentTests
//

import Testing
import PointNMapShared

@Suite("Surface Disruption Overlay Selection")
struct SurfaceDisruptionOverlayTests {
    @Test
    func allModeIncludesOnlyValidRegionMembers() {
        let regions = [
            region(id: "a", indices: [0, 1]),
            region(id: "b", indices: [4])
        ]

        let selection = makeSurfaceDisruptionOverlaySelection(
            regions: regions,
            reviewScope: .all,
            selectedRegionID: nil,
            decisionForRegion: { _ in .keep }
        )

        #expect(selection.validMemberIndices == Set([0, 1, 4]))
        #expect(selection.selectedMemberIndices.isEmpty)
        #expect(!selection.validMemberIndices.contains(2))
        #expect(!selection.validMemberIndices.contains(3))
    }

    @Test
    func individualModeMarksSelectedRegionMembers() {
        let regions = [
            region(id: "a", indices: [0, 1]),
            region(id: "b", indices: [4, 5])
        ]

        let selection = makeSurfaceDisruptionOverlaySelection(
            regions: regions,
            reviewScope: .individual,
            selectedRegionID: "b",
            decisionForRegion: { _ in .keep }
        )

        #expect(selection.validMemberIndices == Set([0, 1, 4, 5]))
        #expect(selection.selectedMemberIndices == Set([4, 5]))
    }

    @Test
    func selectionCanBeHiddenWithoutChangingRegionDecisions() {
        let regions = [
            region(id: "keep", indices: [0, 1]),
            region(id: "discard", indices: [4, 5])
        ]

        let selection = makeSurfaceDisruptionOverlaySelection(
            regions: regions,
            reviewScope: .individual,
            selectedRegionID: "discard",
            isSelectionVisible: false,
            decisionForRegion: { region in
                region.id == "discard" ? .discard : .keep
            }
        )

        #expect(selection.selectedMemberIndices.isEmpty)
        #expect(selection.keptMemberIndices == Set([0, 1]))
        #expect(selection.discardedMemberIndices == Set([4, 5]))
    }

    @Test
    func discardedRegionMembersRemainAddressableForDecisionStyling() {
        let regions = [
            region(id: "keep", indices: [0, 1]),
            region(id: "discard", indices: [4, 5])
        ]

        let selection = makeSurfaceDisruptionOverlaySelection(
            regions: regions,
            reviewScope: .individual,
            selectedRegionID: "discard",
            decisionForRegion: { region in
                region.id == "discard" ? .discard : .keep
            }
        )

        #expect(selection.keptMemberIndices == Set([0, 1]))
        #expect(selection.discardedMemberIndices == Set([4, 5]))
        #expect(selection.selectedMemberIndices == Set([4, 5]))
    }

    @Test
    func missingSelectionFallsBackWithoutCrash() {
        let regions = [
            region(id: "a", indices: [0, 1]),
            region(id: "b", indices: [4])
        ]

        let selection = makeSurfaceDisruptionOverlaySelection(
            regions: regions,
            reviewScope: .individual,
            selectedRegionID: "missing",
            decisionForRegion: { _ in .keep }
        )

        #expect(selection.validMemberIndices == Set([0, 1, 4]))
        #expect(selection.selectedMemberIndices.isEmpty)
        #expect(selection.keptMemberIndices == Set([0, 1, 4]))
        #expect(selection.discardedMemberIndices.isEmpty)
    }

    private func region(id: String, indices: [Int]) -> SurfaceDisruptionRegion {
        SurfaceDisruptionRegion(
            id: id,
            windowIndices: indices,
            gridIndices: [],
            planeCenter: .zero,
            worldCenter: .zero,
            areaSquareMeters: Double(indices.count)
        )
    }
}
