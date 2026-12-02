import CoreLocation
import Foundation
import Testing
@testable import IOSAccessAssessment
@testable import PointNMapShared

@Suite("Annotation feature inline editor")
struct AnnotationFeatureInlineEditorTests {
    @Test("Numeric input uses the selected display units")
    func numericInputUsesSelectedDisplayUnits() throws {
        let preferences = MeasurementUnitPreferences(
            length: .inches,
            area: .squareFeet,
            angle: .radians
        )

        let length = try #require(
            annotationFeatureInlineValue(
                39.370_078_74,
                for: .width,
                using: preferences
            )
        )
        let area = try #require(
            annotationFeatureInlineValue(
                10.763_910_416_7,
                for: .surfaceDisruptionArea,
                using: preferences
            )
        )
        let angle = try #require(
            annotationFeatureInlineValue(
                .pi,
                for: .runningSlope,
                using: preferences
            )
        )

        #expect(try #require(length.canonicalNumericValue).isApproximatelyEqual(to: 1))
        #expect(try #require(area.canonicalNumericValue).isApproximatelyEqual(to: 1))
        #expect(try #require(angle.canonicalNumericValue).isApproximatelyEqual(to: 180))
    }

    @Test("Missing and nonnumeric estimates cannot be restored")
    func missingAndNonnumericEstimatesCannotBeRestored() {
        #expect(!annotationFeatureInlineCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.2),
            calculatedValue: nil
        ))
        #expect(!annotationFeatureInlineCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.2),
            calculatedValue: .flag(true)
        ))
    }

    @Test("Invalid negative estimate cannot be restored")
    func invalidNegativeEstimateCannotBeRestored() {
        #expect(!annotationFeatureInlineCanUseEstimate(
            attribute: .width,
            currentValue: .length(Measurement(value: 1, unit: UnitLength.meters)),
            calculatedValue: .length(Measurement(value: -1, unit: UnitLength.meters))
        ))
    }

    @Test("Nonfinite estimates are unavailable")
    func nonfiniteEstimatesAreUnavailable() {
        #expect(annotationFeatureInlineNumericEstimate(.number(.nan)) == nil)
        #expect(annotationFeatureInlineNumericEstimate(.number(.infinity)) == nil)
        #expect(!annotationFeatureInlineCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(.nan),
            calculatedValue: .number(.nan)
        ))
    }

    @Test("Estimate equal at final precision cannot be restored")
    func roundedEqualEstimateCannotBeRestored() {
        #expect(!annotationFeatureInlineCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.1173),
            calculatedValue: .number(2.117257)
        ))
    }

    @Test("Materially different valid estimate can be restored")
    func materiallyDifferentEstimateCanBeRestored() {
        #expect(annotationFeatureInlineCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.1174),
            calculatedValue: .number(2.117257)
        ))
    }

    @Test("Existing mapped feature initializes its selected element ID")
    func existingMappedFeatureInitializesSelectedElementID() throws {
        let featureClass = try pointFeatureClass()
        let point = makePoint(id: "existing-point", featureClass: featureClass)
        let feature = makeMappedFeature(
            featureClass: featureClass,
            isExisting: true,
            oswElement: point
        )

        #expect(annotationFeatureInlineSelectedElementID(for: feature) == "existing-point")
    }

    @Test("New mapped feature initializes without a selected element ID")
    func newMappedFeatureInitializesWithoutSelectedElementID() throws {
        let feature = makeMappedFeature(featureClass: try pointFeatureClass())

        #expect(annotationFeatureInlineSelectedElementID(for: feature) == nil)
    }

    private func pointFeatureClass() throws -> AccessibilityFeatureClass {
        try #require(
            AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first {
                $0.kind.oswPolicy.oswElementClass.geometry == .point
            }
        )
    }

    private func makeMappedFeature(
        featureClass: AccessibilityFeatureClass,
        isExisting: Bool = false,
        oswElement: (any OSWElement)? = nil
    ) -> MappedEditableAccessibilityFeature {
        MappedEditableAccessibilityFeature(
            accessibilityFeatureClass: featureClass,
            contourDetails: ContourDetails(
                centroid: .zero,
                boundingBox: .zero,
                normalizedPoints: [],
                area: 0,
                perimeter: 0
            ),
            locationDetails: nil,
            isExisting: isExisting,
            oswElement: oswElement,
            calculatedAttributeValues: [:],
            attributeValues: [:],
            experimentalAttributeValues: [:]
        )
    }

    private func makePoint(
        id: String,
        featureClass: AccessibilityFeatureClass
    ) -> OSWPoint {
        OSWPoint(
            id: id,
            version: "1",
            oswElementClass: featureClass.kind.oswPolicy.oswElementClass,
            latitude: 47.6,
            longitude: -122.3,
            attributeValues: [:],
            experimentalAttributeValues: [:],
            additionalTags: [:]
        )
    }
}

private extension Double {
    func isApproximatelyEqual(to expected: Double) -> Bool {
        abs(self - expected) < 0.000_000_1
    }
}
