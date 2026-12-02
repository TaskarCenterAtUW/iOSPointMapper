import Foundation
import Testing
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
}

private extension Double {
    func isApproximatelyEqual(to expected: Double) -> Bool {
        abs(self - expected) < 0.000_000_1
    }
}
