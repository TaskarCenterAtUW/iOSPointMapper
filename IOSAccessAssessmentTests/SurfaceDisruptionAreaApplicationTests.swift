//
//  SurfaceDisruptionAreaApplicationTests.swift
//  IOSAccessAssessmentTests
//

import CoreImage
import Testing
@testable import IOSAccessAssessment
import PointNMapShared

@MainActor
@Suite("Surface Disruption Area Application")
struct SurfaceDisruptionAreaApplicationTests {
    @Test
    func acceptedAreaWritesCanonicalSquareMeters() throws {
        let feature = makeSidewalk()

        try applyAcceptedSurfaceDisruptionArea(
            1.25,
            to: [feature],
            isAttributeSelected: true
        )

        let finalValue = try #require(feature.attributeValues[.surfaceDisruptionArea] ?? nil)
        let calculatedValue = try #require(feature.calculatedAttributeValues[.surfaceDisruptionArea] ?? nil)
        #expect(finalValue.canonicalNumericValue == 1.25)
        #expect(calculatedValue.canonicalNumericValue == 1.25)
        guard case .area(let measurement) = calculatedValue else {
            Issue.record("Expected a canonical area value")
            return
        }
        #expect(measurement.unit == .squareMeters)
    }

    @Test
    func discardedRegionsAreExcludedFromAppliedArea() throws {
        let feature = makeSidewalk()
        let model = SurfaceDisruptionAnnotationViewModel(regions: [
            region(id: "kept", area: 2),
            region(id: "discarded", area: 3)
        ])
        model.selectRegion(id: "discarded")
        model.setIndividualDecision(.discard)

        try applyAcceptedSurfaceDisruptionArea(
            model.acceptedAreaSquareMeters,
            to: [feature],
            isAttributeSelected: true
        )

        #expect((feature.attributeValues[.surfaceDisruptionArea] ?? nil)?.canonicalNumericValue == 2)
    }

    @Test
    func emptyValidRegionsWriteZeroArea() throws {
        let feature = makeSidewalk()

        try applyAcceptedSurfaceDisruptionArea(
            0,
            to: [feature],
            isAttributeSelected: true
        )

        #expect((feature.attributeValues[.surfaceDisruptionArea] ?? nil)?.canonicalNumericValue == 0)
    }

    @Test
    func unselectedAttributeLeavesExistingValueUnchanged() throws {
        let feature = makeSidewalk()
        try feature.setAttributeValue(
            try #require(AccessibilityFeatureAttribute.surfaceDisruptionArea.value(from: 9)),
            for: .surfaceDisruptionArea,
            isCalculated: true
        )

        try applyAcceptedSurfaceDisruptionArea(
            1,
            to: [feature],
            isAttributeSelected: false
        )

        #expect((feature.attributeValues[.surfaceDisruptionArea] ?? nil)?.canonicalNumericValue == 9)
    }

    @Test
    func discardedSidewalkIsNotPrepared() throws {
        let feature = makeSidewalk()
        feature.setIndividualAnnotationDecision(.discard)

        try applyAcceptedSurfaceDisruptionArea(
            1,
            to: [feature],
            isAttributeSelected: true
        )

        #expect(feature.attributeValues[.surfaceDisruptionArea] == nil)
    }

    @Test
    func applyingAcceptedAreaIsIdempotent() throws {
        let feature = makeSidewalk()

        try applyAcceptedSurfaceDisruptionArea(1.23456, to: [feature], isAttributeSelected: true)
        let firstFinalValue = feature.attributeValues[.surfaceDisruptionArea] ?? nil
        let firstCalculatedValue = feature.calculatedAttributeValues[.surfaceDisruptionArea] ?? nil
        try applyAcceptedSurfaceDisruptionArea(1.23456, to: [feature], isAttributeSelected: true)

        #expect(feature.attributeValues[.surfaceDisruptionArea] ?? nil == firstFinalValue)
        #expect(feature.calculatedAttributeValues[.surfaceDisruptionArea] ?? nil == firstCalculatedValue)
    }

    private func makeSidewalk() -> EditableAccessibilityFeature {
        EditableAccessibilityFeature(
            accessibilityFeatureClass: AccessibilityFeatureClass(
                id: AccessibilityFeatureKind.sidewalk.rawValue,
                name: AccessibilityFeatureKind.sidewalk.rawValue,
                kind: .sidewalk,
                grayscaleValue: 0,
                labelValue: 0,
                color: .black
            ),
            contourDetails: ContourDetails(
                centroid: .zero,
                boundingBox: .zero,
                normalizedPoints: [],
                area: 0,
                perimeter: 0
            ),
            locationDetails: nil,
            calculatedAttributeValues: [:],
            attributeValues: [:],
            experimentalAttributeValues: [:]
        )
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
}
