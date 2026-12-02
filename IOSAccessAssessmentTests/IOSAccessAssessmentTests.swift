//
//  IOSAccessAssessmentTests.swift
//  IOSAccessAssessmentTests
//
//  Created by Sai on 1/24/24.
//

import Foundation
import XCTest
import CoreLocation
import CoreImage
import MapKit
import UIKit
@testable import IOSAccessAssessment
@testable import PointNMapShared
import PointNMapShaderTypes

final class IOSAccessAssessmentTests: XCTestCase {
    func testDecisionControlStateUsesInheritedGroupDecision() {
        let state = AnnotationDecisionControlState(
            groupDecision: .keep,
            individualDecision: nil
        )

        XCTAssertEqual(state.selectedDecision, .keep)
        XCTAssertEqual(state.source, .group)
        XCTAssertFalse(state.showsUseGroupDecision)
    }

    func testDecisionControlStateUsesDifferingIndividualChoice() {
        let state = AnnotationDecisionControlState(
            groupDecision: .keep,
            individualDecision: .discard
        )

        XCTAssertEqual(state.selectedDecision, .discard)
        XCTAssertEqual(state.source, .individual)
        XCTAssertTrue(state.showsUseGroupDecision)
    }

    func testDecisionControlStateTreatsMatchingIndividualChoiceAsOverride() {
        let state = AnnotationDecisionControlState(
            groupDecision: .keep,
            individualDecision: .keep
        )

        XCTAssertEqual(state.selectedDecision, .keep)
        XCTAssertEqual(state.source, .individual)
        XCTAssertTrue(state.showsUseGroupDecision)
    }

    func testDecisionControlStateUsesDiscardGroupDecision() {
        let state = AnnotationDecisionControlState(
            groupDecision: .discard,
            individualDecision: nil
        )

        XCTAssertEqual(state.selectedDecision, .discard)
        XCTAssertEqual(state.source, .group)
        XCTAssertFalse(state.showsUseGroupDecision)
    }

    func testSelectionSpotlightDimsOutsideAndClearsSelectedInterior() throws {
        let feature = DetectedAccessibilityFeature(
            accessibilityFeatureClass: try featureClass(isUniquePerCapture: true),
            contourDetails: ContourDetails(normalizedPoints: [
                SIMD2<Float>(0.25, 0.25),
                SIMD2<Float>(0.75, 0.25),
                SIMD2<Float>(0.75, 0.75),
                SIMD2<Float>(0.25, 0.75)
            ])
        )

        let image = try XCTUnwrap(
            ContourFeatureRasterizer.rasterizeSelectionSpotlight(
                detectedFeature: feature,
                size: CGSize(width: 100, height: 100)
            )
        )
        let pixels = rgbaPixels(from: image)

        let outside = pixels(5, 5)
        XCTAssertEqual(outside.red, 0)
        XCTAssertEqual(outside.green, 0)
        XCTAssertEqual(outside.blue, 0)
        XCTAssertGreaterThan(outside.alpha, 40)
        XCTAssertLessThan(outside.alpha, 90)

        let interior = pixels(50, 50)
        XCTAssertEqual(interior.alpha, 0)

        let whiteBoundary = pixels(25, 50)
        XCTAssertGreaterThan(whiteBoundary.red, 220)
        XCTAssertGreaterThan(whiteBoundary.green, 220)
        XCTAssertGreaterThan(whiteBoundary.blue, 220)
        XCTAssertGreaterThan(whiteBoundary.alpha, 220)

        let darkBacking = pixels(17, 50)
        XCTAssertLessThan(darkBacking.red, 80)
        XCTAssertLessThan(darkBacking.green, 80)
        XCTAssertLessThan(darkBacking.blue, 80)
        XCTAssertGreaterThan(darkBacking.alpha, 200)
    }

    func testAnnotationImageSelectionStoresFeatureAndZeroBasedIndex() throws {
        let feature = makeMappedFeature(
            featureClass: try featureClass(isUniquePerCapture: false)
        )

        let selection = AnnotationImageSelection(feature: feature, index: 2)

        XCTAssertEqual(selection.feature.id, feature.id)
        XCTAssertEqual(selection.index, 2)
    }

    func testMultiInstanceFeatureDefaultsToGroupKeep() throws {
        let feature = makeEditableFeature(
            featureClass: try featureClass(isUniquePerCapture: false)
        )

        XCTAssertEqual(feature.groupAnnotationDecision, .keep)
        XCTAssertNil(feature.individualAnnotationDecision)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testUniqueFeatureDefaultsToDirectIndividualKeep() throws {
        let feature = makeEditableFeature(
            featureClass: try featureClass(isUniquePerCapture: true)
        )

        XCTAssertNil(feature.groupAnnotationDecision)
        XCTAssertEqual(feature.individualAnnotationDecision, .keep)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testIndividualDiscardOverridesGroupKeepAndIsException() throws {
        let feature = makeEditableFeature(
            featureClass: try featureClass(isUniquePerCapture: false)
        )

        feature.setIndividualAnnotationDecision(.discard)

        XCTAssertEqual(feature.effectiveAnnotationDecision, .discard)
        XCTAssertTrue(feature.isAnnotationDecisionException)
    }

    func testMatchingIndividualKeepIsExplicitButNotException() throws {
        let feature = makeEditableFeature(
            featureClass: try featureClass(isUniquePerCapture: false)
        )

        feature.setIndividualAnnotationDecision(.keep)

        XCTAssertEqual(feature.individualAnnotationDecision, .keep)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testChangingGroupDecisionPreservesIndividualChoiceAndRecalculatesException() throws {
        let feature = makeEditableFeature(
            featureClass: try featureClass(isUniquePerCapture: false)
        )
        feature.setIndividualAnnotationDecision(.keep)

        feature.setGroupAnnotationDecision(.discard)

        XCTAssertEqual(feature.individualAnnotationDecision, .keep)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertTrue(feature.isAnnotationDecisionException)
    }

    func testMultiInstanceReviewStartsInAllAndSelectsFirstInstanceWhenRequested() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let firstFeature = makeMappedFeature(featureClass: featureClass)
        let secondFeature = makeMappedFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewModel()

        try viewModel.setInstances([firstFeature, secondFeature], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .all)
        XCTAssertNil(viewModel.currentFeature)

        try viewModel.setReviewScope(.individual, currentClass: featureClass)

        XCTAssertEqual(viewModel.currentFeature?.id, firstFeature.id)
    }

    func testReviewScopeRestoresLastSelectedFeatureByID() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let firstFeature = makeMappedFeature(featureClass: featureClass)
        let secondFeature = makeMappedFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewModel()
        try viewModel.setInstances([firstFeature, secondFeature], currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)
        try viewModel.setIndex(index: 1)

        try viewModel.setReviewScope(.all, currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)

        XCTAssertEqual(viewModel.currentFeature?.id, secondFeature.id)
    }

    func testOneDetectionMultiInstanceClassStillStartsInAll() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let feature = makeMappedFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewModel()

        try viewModel.setInstances([feature], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .all)
        XCTAssertNil(viewModel.currentFeature)
    }

    func testUniqueClassUsesDirectIndividualReview() throws {
        let featureClass = try featureClass(isUniquePerCapture: true)
        let feature = makeMappedFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewModel()

        try viewModel.setInstances([feature], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .individual)
        XCTAssertEqual(viewModel.currentFeature?.id, feature.id)
    }

    func testUniqueClassWithNoInstancesKeepsSelectionEmpty() throws {
        let featureClass = try featureClass(isUniquePerCapture: true)
        let viewModel = AnnotationFeatureSelectionViewModel()

        try viewModel.setInstances([], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .individual)
        XCTAssertNil(viewModel.currentIndex)
        XCTAssertNil(viewModel.currentFeature)
    }

    func testMultiInstanceClassWithNoInstancesStartsInAllWithEmptySelection() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let viewModel = AnnotationFeatureSelectionViewModel()

        try viewModel.setInstances([], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .all)
        XCTAssertNil(viewModel.currentIndex)
        XCTAssertNil(viewModel.currentFeature)
        XCTAssertEqual(
            viewModel.decisionSummary,
            AnnotationDecisionSummary(keptCount: 0, discardedCount: 0, exceptionCount: 0)
        )
    }

    func testGroupDecisionPreservesIndividualChoicesAndSummaryCountsExceptions() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let explicitKeep = makeMappedFeature(featureClass: featureClass)
        let inheritedDiscard = makeMappedFeature(featureClass: featureClass)
        let explicitDiscard = makeMappedFeature(featureClass: featureClass)
        explicitKeep.setIndividualAnnotationDecision(.keep)
        explicitDiscard.setIndividualAnnotationDecision(.discard)
        let viewModel = AnnotationFeatureSelectionViewModel()
        try viewModel.setInstances(
            [explicitKeep, inheritedDiscard, explicitDiscard],
            currentClass: featureClass
        )

        viewModel.setGroupDecision(.discard)

        XCTAssertEqual(explicitKeep.individualAnnotationDecision, .keep)
        XCTAssertEqual(explicitDiscard.individualAnnotationDecision, .discard)
        XCTAssertEqual(viewModel.groupDecision, .discard)
        XCTAssertEqual(
            viewModel.decisionSummary,
            AnnotationDecisionSummary(keptCount: 1, discardedCount: 2, exceptionCount: 1)
        )
    }

    func testClearIndividualDecisionRestoresGroupInheritance() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let feature = makeMappedFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewModel()
        try viewModel.setInstances([feature], currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)
        viewModel.setIndividualDecision(.keep)

        XCTAssertEqual(feature.individualAnnotationDecision, .keep)

        viewModel.clearIndividualDecision()

        XCTAssertNil(feature.individualAnnotationDecision)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testBaseMultiInstanceReviewStartsInAllAndSelectsFirstInstanceWhenRequested() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let firstFeature = makeEditableFeature(featureClass: featureClass)
        let secondFeature = makeEditableFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()

        try viewModel.setInstances([firstFeature, secondFeature], currentClass: featureClass)

        let reviewScope: AnnotationReviewScope = viewModel.reviewScope
        XCTAssertEqual(reviewScope, .all)
        XCTAssertNil(viewModel.currentFeature)

        try viewModel.setReviewScope(.individual, currentClass: featureClass)

        XCTAssertEqual(viewModel.currentFeature?.id, firstFeature.id)
    }

    func testBaseReviewScopeRestoresLastSelectedFeatureByID() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let firstFeature = makeEditableFeature(featureClass: featureClass)
        let secondFeature = makeEditableFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()
        try viewModel.setInstances([firstFeature, secondFeature], currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)
        try viewModel.setIndex(index: 1)

        try viewModel.setReviewScope(.all, currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)

        XCTAssertEqual(viewModel.currentFeature?.id, secondFeature.id)
    }

    func testBaseOneDetectionMultiInstanceClassStillStartsInAll() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let feature = makeEditableFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()

        try viewModel.setInstances([feature], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .all)
        XCTAssertNil(viewModel.currentFeature)
    }

    func testBaseUniqueClassWithNoInstancesKeepsSelectionEmpty() throws {
        let featureClass = try featureClass(isUniquePerCapture: true)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()

        try viewModel.setInstances([], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .individual)
        XCTAssertNil(viewModel.currentIndex)
        XCTAssertNil(viewModel.currentFeature)
    }

    func testBaseMultiInstanceClassWithNoInstancesHasZeroSummary() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()

        try viewModel.setInstances([], currentClass: featureClass)

        XCTAssertEqual(viewModel.reviewScope, .all)
        XCTAssertNil(viewModel.currentIndex)
        XCTAssertNil(viewModel.currentFeature)
        XCTAssertEqual(
            viewModel.decisionSummary,
            AnnotationDecisionSummary(keptCount: 0, discardedCount: 0, exceptionCount: 0)
        )
    }

    func testBaseGroupDecisionPreservesIndividualChoicesAndCountsExceptions() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let explicitKeep = makeEditableFeature(featureClass: featureClass)
        let inheritedDiscard = makeEditableFeature(featureClass: featureClass)
        let explicitDiscard = makeEditableFeature(featureClass: featureClass)
        explicitKeep.setIndividualAnnotationDecision(.keep)
        explicitDiscard.setIndividualAnnotationDecision(.discard)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()
        try viewModel.setInstances(
            [explicitKeep, inheritedDiscard, explicitDiscard],
            currentClass: featureClass
        )

        viewModel.setGroupDecision(.discard)

        XCTAssertEqual(explicitKeep.individualAnnotationDecision, .keep)
        XCTAssertEqual(explicitDiscard.individualAnnotationDecision, .discard)
        XCTAssertEqual(viewModel.groupDecision, .discard)
        XCTAssertEqual(
            viewModel.decisionSummary,
            AnnotationDecisionSummary(keptCount: 1, discardedCount: 2, exceptionCount: 1)
        )
    }

    func testBaseMatchingIndividualDecisionIsExplicitButNotException() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let feature = makeEditableFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()
        try viewModel.setInstances([feature], currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)

        viewModel.setIndividualDecision(.keep)

        XCTAssertEqual(feature.individualAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testBaseClearIndividualDecisionRestoresGroupInheritance() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let feature = makeEditableFeature(featureClass: featureClass)
        let viewModel = AnnotationFeatureSelectionViewBaseModel()
        try viewModel.setInstances([feature], currentClass: featureClass)
        try viewModel.setReviewScope(.individual, currentClass: featureClass)
        viewModel.setIndividualDecision(.discard)

        viewModel.clearIndividualDecision()

        XCTAssertNil(feature.individualAnnotationDecision)
        XCTAssertEqual(feature.effectiveAnnotationDecision, .keep)
        XCTAssertFalse(feature.isAnnotationDecisionException)
    }

    func testUploadSelectionKeepsAllInstancesForGroupKeep() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let features = [
            makeMappedFeature(featureClass: featureClass),
            makeMappedFeature(featureClass: featureClass)
        ]

        XCTAssertEqual(featuresKeptForUpload(features, for: featureClass).count, 2)
    }

    func testUploadSelectionExcludesIndividualDiscardFromGroupKeep() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let kept = makeMappedFeature(featureClass: featureClass)
        let discarded = makeMappedFeature(featureClass: featureClass)
        discarded.setIndividualAnnotationDecision(.discard)

        let result = featuresKeptForUpload([kept, discarded], for: featureClass)

        XCTAssertEqual(result.map(\.id), [kept.id])
    }

    func testUploadSelectionKeepsNoneForGroupDiscardWithoutOverrides() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let features = [
            makeMappedFeature(featureClass: featureClass),
            makeMappedFeature(featureClass: featureClass)
        ]
        features.forEach { $0.setGroupAnnotationDecision(.discard) }

        XCTAssertTrue(featuresKeptForUpload(features, for: featureClass).isEmpty)
    }

    func testUploadSelectionKeepsIndividualKeepExceptionFromGroupDiscard() throws {
        let featureClass = try featureClass(isUniquePerCapture: false)
        let exception = makeMappedFeature(featureClass: featureClass)
        let discarded = makeMappedFeature(featureClass: featureClass)
        [exception, discarded].forEach { $0.setGroupAnnotationDecision(.discard) }
        exception.setIndividualAnnotationDecision(.keep)

        let result = featuresKeptForUpload([exception, discarded], for: featureClass)

        XCTAssertEqual(result.map(\.id), [exception.id])
    }

    func testUploadSelectionExcludesDiscardedUniqueInstance() throws {
        let featureClass = try featureClass(isUniquePerCapture: true)
        let feature = makeMappedFeature(featureClass: featureClass)
        feature.setIndividualAnnotationDecision(.discard)

        XCTAssertTrue(featuresKeptForUpload([feature], for: featureClass).isEmpty)
    }

    func testUploadSelectionExcludesFeaturesFromOtherClasses() throws {
        let targetFeatureClass = try featureClass(isUniquePerCapture: false)
        let otherFeatureClass = try featureClass(isUniquePerCapture: true)
        let matching = makeMappedFeature(featureClass: targetFeatureClass)
        let other = makeMappedFeature(featureClass: otherFeatureClass)

        let result = featuresKeptForUpload([matching, other], for: targetFeatureClass)

        XCTAssertEqual(result.map(\.id), [matching.id])
    }

    func testOnlyConfiguredAttributesRequireNonNegativeNumericValues() {
        let expectedNonNegativeAttributes: Set<AccessibilityFeatureAttribute> = [
            .width,
            .widthLegacy,
            .widthFromImage,
            .runningSlope,
            .crossSlope,
            .surfaceDisruption,
            .heightFromGround,
            .surfaceDisruptionArea,
            .surfaceDisruptionLength,
            .turningSpaceWidth,
            .turningSpaceLength
        ]

        let actualNonNegativeAttributes = Set(
            AccessibilityFeatureAttribute.allCases.filter {
                $0.numericConstraints == .nonNegative
            }
        )

        XCTAssertEqual(actualNonNegativeAttributes, expectedNonNegativeAttributes)
    }

    func testAnnotationHelpConfigurationUsesSidewalkCapabilities() throws {
        let featureClass = try XCTUnwrap(
            AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first {
                $0.kind == .sidewalk
            }
        )

        let configuration = AnnotationHelpConfiguration(featureClass: featureClass)

        XCTAssertEqual(configuration.featureClassName, featureClass.name)
        XCTAssertTrue(configuration.isUniquePerCapture)
        XCTAssertTrue(configuration.hasSurfaceDisruption)
        XCTAssertEqual(
            configuration.sections,
            [
                .overview,
                .reviewThisInstance,
                .viewOrEditDetails,
                .inspectImage,
                .checkResult,
                .keepAndDiscardExamples,
                .surfaceDisruption
            ]
        )
    }

    func testAnnotationHelpConfigurationUsesCurbRampCapabilities() throws {
        let featureClass = try XCTUnwrap(
            AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first {
                $0.kind == .curbRamp
            }
        )

        let configuration = AnnotationHelpConfiguration(featureClass: featureClass)

        XCTAssertEqual(configuration.featureClassName, featureClass.name)
        XCTAssertTrue(configuration.isUniquePerCapture)
        XCTAssertFalse(configuration.hasSurfaceDisruption)
        XCTAssertEqual(
            configuration.sections,
            [
                .overview,
                .reviewThisInstance,
                .viewOrEditDetails,
                .inspectImage,
                .checkResult,
                .keepAndDiscardExamples
            ]
        )
    }

    func testAnnotationHelpConfigurationUsesClassCapabilityForMultiInstanceHelp() throws {
        let featureClass = try XCTUnwrap(
            AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first {
                $0.kind == .pole
            }
        )

        let configuration = AnnotationHelpConfiguration(featureClass: featureClass)

        XCTAssertEqual(configuration.featureClassName, featureClass.name)
        XCTAssertFalse(configuration.isUniquePerCapture)
        XCTAssertFalse(configuration.hasSurfaceDisruption)
        XCTAssertEqual(
            configuration.sections,
            [
                .overview,
                .chooseWhatToReview,
                .individualChoicesTakePriority,
                .viewOrEditDetails,
                .inspectImage,
                .checkResult,
                .multiInstanceExamples
            ]
        )
    }

    func testAnnotationHelpIllustrationsLoadFromSharedBundle() {
        let assetNames = [
            "annotation_help_unique_review",
            "annotation_help_scope",
            "annotation_help_exceptions",
            "annotation_help_overlays",
            "annotation_example_keep",
            "annotation_example_borderline",
            "annotation_example_discard",
            "annotation_multi_example_keep",
            "annotation_multi_example_incorrect",
            "annotation_multi_example_duplicate",
            "annotation_help_surface_disruption"
        ]

        for assetName in assetNames {
            XCTAssertNotNil(
                UIImage(
                    named: assetName,
                    in: PointNMapSharedResources.bundle,
                    compatibleWith: nil
                ),
                "Missing shared annotation-help asset: \(assetName)"
            )
        }
    }

    func testCaptureHelpPlaceholdersLoadFromSharedBundle() {
        let assetNames = [
            "capture_help_object_good",
            "capture_help_object_adjust",
            "capture_help_sidewalk_direction",
            "capture_help_sidewalk_good",
            "capture_help_sidewalk_adjust"
        ]

        for assetName in assetNames {
            XCTAssertNotNil(
                UIImage(
                    named: assetName,
                    in: PointNMapSharedResources.bundle,
                    compatibleWith: nil
                ),
                "Missing shared capture-help asset: \(assetName)"
            )
        }
    }

    func testOnlySidewalkSupportsSurfaceDisruptionOverlay() {
        XCTAssertTrue(AccessibilityFeatureKind.sidewalk.hasSurfaceDisruption)

        for featureKind in AccessibilityFeatureKind.allCases where featureKind != .sidewalk {
            XCTAssertFalse(
                featureKind.hasSurfaceDisruption,
                "\(featureKind.rawValue) should not support the surface-disruption overlay"
            )
        }
    }

    @available(iOS 17.0, *)
    func testAnnotationReviewTipUsesUniqueClassGuidance() {
        XCTAssertEqual(
            AnnotationReviewInfoTip.messageText(isUniquePerCapture: true),
            "Keep the highlighted detection if it represents the real feature. Small gaps are okay; discard it when substantial areas are missing or it covers the wrong area."
        )
    }

    @available(iOS 17.0, *)
    func testAnnotationReviewTipUsesMultiInstanceGuidance() {
        XCTAssertEqual(
            AnnotationReviewInfoTip.messageText(isUniquePerCapture: false),
            "Use All to review the group, or Individual to correct one detection. Keep detections that represent real features; discard missing, substantially incomplete, or misplaced detections."
        )
    }

    func testSetterRejectsNegativeValueForNonNegativeAttribute() throws {
        let feature = try makeEditableFeature()

        XCTAssertThrowsError(
            try feature.setAttributeValue(
                .length(Measurement(value: -1, unit: UnitLength.meters)),
                for: .width
            )
        ) { error in
            guard case AccessibilityFeatureError.attributeValueOutOfRange(
                attribute: .width,
                value: -1,
                minimum: 0,
                maximum: nil
            ) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }

        XCTAssertNil(feature.attributeValues[.width] ?? nil)
    }

    func testSetterAllowsZeroForNonNegativeAttribute() throws {
        let feature = try makeEditableFeature()

        try feature.setAttributeValue(
            .length(Measurement(value: 0, unit: UnitLength.meters)),
            for: .width
        )

        let storedValue = try XCTUnwrap(feature.attributeValues[.width] ?? nil)
        XCTAssertEqual(storedValue.canonicalNumericValue, 0)
    }

    func testSetterAllowsNegativeValueForSignedAttribute() throws {
        let feature = try makeEditableFeature()

        try feature.setAttributeValue(
            .length(Measurement(value: -1, unit: UnitLength.meters)),
            for: .rampWidth
        )

        let storedValue = try XCTUnwrap(feature.attributeValues[.rampWidth] ?? nil)
        XCTAssertEqual(storedValue.canonicalNumericValue, -1)
    }

    func testNegativeEstimateCannotBeRestoredForNonNegativeAttribute() {
        XCTAssertFalse(annotationFeatureDetailCanUseEstimate(
            attribute: .width,
            currentValue: .length(Measurement(value: 1, unit: UnitLength.meters)),
            calculatedValue: .length(Measurement(value: -1, unit: UnitLength.meters))
        ))
    }

    func testFinalAttributeNumberRoundsToConfiguredPrecision() throws {
        let rounded = try XCTUnwrap(
            AccessibilityFeatureAttribute.Value.number(2.117257)
                .roundedForFinalAttribute()
                .canonicalNumericValue
        )

        XCTAssertEqual(PointNMapConstants.finalAttributePrecision, 4)
        XCTAssertEqual(rounded, 2.1173, accuracy: 0.000_000_1)
    }

    func testFinalAttributeNegativeNumberRoundsToNearestValue() throws {
        let rounded = try XCTUnwrap(
            AccessibilityFeatureAttribute.Value.number(-1.23459)
                .roundedForFinalAttribute()
                .canonicalNumericValue
        )

        XCTAssertEqual(rounded, -1.2346, accuracy: 0.000_000_1)
    }

    func testFinalAttributeRoundingDoesNotOverflowFiniteValue() throws {
        let rounded = try XCTUnwrap(
            AccessibilityFeatureAttribute.Value.number(.greatestFiniteMagnitude)
                .roundedForFinalAttribute()
                .canonicalNumericValue
        )

        XCTAssertTrue(rounded.isFinite)
        XCTAssertEqual(rounded, .greatestFiniteMagnitude)
    }

    func testFinalAttributeLengthAndAngleRoundInCanonicalUnits() throws {
        let length = try XCTUnwrap(
            AccessibilityFeatureAttribute.Value.length(
                Measurement(value: 211.7257, unit: UnitLength.centimeters)
            )
            .roundedForFinalAttribute()
            .canonicalNumericValue
        )
        let angle = try XCTUnwrap(
            AccessibilityFeatureAttribute.Value.angle(
                Measurement(value: 0.123456, unit: UnitAngle.radians)
            )
            .roundedForFinalAttribute()
            .canonicalNumericValue
        )

        XCTAssertEqual(length, 2.1173, accuracy: 0.000_000_1)
        XCTAssertEqual(angle, 7.0735, accuracy: 0.000_000_1)
    }

    func testSurfaceDisruptionAreaUsesCanonicalSquareMeters() throws {
        XCTAssertEqual(AccessibilityFeatureAttribute.surfaceDisruptionArea.valueType, .area)
        XCTAssertEqual(
            AccessibilityFeatureAttribute.surfaceDisruptionArea.canonicalUnit?.symbol,
            UnitArea.squareMeters.symbol
        )

        let value = try XCTUnwrap(
            AccessibilityFeatureAttribute.surfaceDisruptionArea.value(from: 1.25)
        )
        guard case .area(let measurement) = value else {
            return XCTFail("Expected an area value, got \(value)")
        }
        XCTAssertEqual(measurement.unit, .squareMeters)
        XCTAssertEqual(measurement.value, 1.25, accuracy: 0.000_000_1)
    }

    func testFinalAttributeAreaRoundsInCanonicalSquareMeters() throws {
        let rounded = AccessibilityFeatureAttribute.Value.area(
            Measurement(value: 10.763_921_501, unit: UnitArea.squareFeet)
        ).roundedForFinalAttribute()

        guard case .area(let measurement) = rounded else {
            return XCTFail("Expected rounded area value, got \(rounded)")
        }
        XCTAssertEqual(measurement.unit, .squareMeters)
        XCTAssertEqual(measurement.value, 1.0, accuracy: 0.000_000_1)
    }

    func testAreaValueCodableRoundTripPreservesMeasurement() throws {
        let value = AccessibilityFeatureAttribute.Value.area(
            Measurement(value: 2.75, unit: UnitArea.squareMeters)
        )

        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(
            AccessibilityFeatureAttribute.Value.self,
            from: data
        )

        XCTAssertEqual(decoded, value)
    }

    func testSetterRejectsNegativeSurfaceDisruptionArea() throws {
        let feature = try makeEditableFeature()

        XCTAssertThrowsError(
            try feature.setAttributeValue(
                .area(Measurement(value: -0.01, unit: UnitArea.squareMeters)),
                for: .surfaceDisruptionArea
            )
        )
        XCTAssertNil(feature.attributeValues[.surfaceDisruptionArea] ?? nil)
    }

    func testCanonicalNumericValueConvertsMeasurementsToCanonicalUnits() throws {
        let length = AccessibilityFeatureAttribute.Value.length(
            Measurement(value: 250, unit: UnitLength.centimeters)
        )
        let area = AccessibilityFeatureAttribute.Value.area(
            Measurement(value: 10.763_910_416_7, unit: UnitArea.squareFeet)
        )
        let angle = AccessibilityFeatureAttribute.Value.angle(
            Measurement(value: .pi / 2, unit: UnitAngle.radians)
        )

        XCTAssertEqual(try XCTUnwrap(length.canonicalNumericValue), 2.5, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(area.canonicalNumericValue), 1.0, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(angle.canonicalNumericValue), 90.0, accuracy: 0.000_000_1)
        XCTAssertEqual(
            AccessibilityFeatureAttribute.Value.number(3.25).canonicalNumericValue,
            3.25
        )
    }

    func testNonnumericValuesHaveNoCanonicalNumericValue() {
        let flag = AccessibilityFeatureAttribute.Value.flag(true)
        let category = AccessibilityFeatureAttribute.Value.categorical(
            AnyCategoricalValue(SurfaceIntegrityStatus.severe)
        )

        XCTAssertNil(flag.canonicalNumericValue)
        XCTAssertNil(category.canonicalNumericValue)
    }

    func testPrimitiveValuePreservesEveryAttributeValueKind() {
        let measurementPrimitives = [
            AccessibilityFeatureAttribute.Value.length(
                Measurement(value: 100, unit: UnitLength.centimeters)
            ).primitiveValue,
            AccessibilityFeatureAttribute.Value.area(
                Measurement(value: 10.763_910_416_7, unit: UnitArea.squareFeet)
            ).primitiveValue,
            AccessibilityFeatureAttribute.Value.angle(
                Measurement(value: .pi, unit: UnitAngle.radians)
            ).primitiveValue
        ]
        let expectedMeasurementValues = [1.0, 1.0, 180.0]
        for (primitive, expected) in zip(measurementPrimitives, expectedMeasurementValues) {
            guard case .number(let value) = primitive else {
                return XCTFail("Expected numeric primitive, got \(primitive)")
            }
            XCTAssertEqual(value, expected, accuracy: 0.000_000_1)
        }
        XCTAssertEqual(
            AccessibilityFeatureAttribute.Value.number(4.5).primitiveValue,
            .number(4.5)
        )
        XCTAssertEqual(
            AccessibilityFeatureAttribute.Value.flag(false).primitiveValue,
            .boolean(false)
        )
        XCTAssertEqual(
            AccessibilityFeatureAttribute.Value.categorical(
                AnyCategoricalValue(SurfaceIntegrityStatus.moderate)
            ).primitiveValue,
            .string("moderate")
        )
    }

    func testPrimitiveValueSerializesUsingExistingOSWRepresentation() {
        XCTAssertEqual(AccessibilityFeatureAttribute.PrimitiveValue.number(1.234).oswTagValue, "1.23")
        XCTAssertEqual(AccessibilityFeatureAttribute.PrimitiveValue.boolean(true).oswTagValue, "yes")
        XCTAssertEqual(AccessibilityFeatureAttribute.PrimitiveValue.boolean(false).oswTagValue, "no")
        XCTAssertEqual(AccessibilityFeatureAttribute.PrimitiveValue.string("severe").oswTagValue, "severe")
        XCTAssertNil(AccessibilityFeatureAttribute.PrimitiveValue.number(.nan).oswTagValue)
        XCTAssertNil(AccessibilityFeatureAttribute.PrimitiveValue.number(.infinity).oswTagValue)
    }

    func testSharedOSWAttributeTagSerializerUsesCanonicalUnits() {
        let tags = OSWAttributeTagSerializer.tags(
            from: [
                .width: .length(Measurement(value: 3.280_839_895, unit: UnitLength.feet)),
                .surfaceDisruptionArea: .area(
                    Measurement(value: 10.763_910_416_7, unit: UnitArea.squareFeet)
                ),
                .runningSlope: .angle(Measurement(value: .pi, unit: UnitAngle.radians)),
                .surfaceDisruption: nil,
                .heightFromGround: .number(.nan)
            ]
        )

        XCTAssertEqual(tags[AccessibilityFeatureAttribute.width.osmTagKey], "1.00")
        XCTAssertEqual(tags[AccessibilityFeatureAttribute.surfaceDisruptionArea.osmTagKey], "1.00")
        XCTAssertEqual(tags[AccessibilityFeatureAttribute.runningSlope.osmTagKey], "180.00")
        XCTAssertNil(tags[AccessibilityFeatureAttribute.surfaceDisruption.osmTagKey])
        XCTAssertNil(tags[AccessibilityFeatureAttribute.heightFromGround.osmTagKey])
    }

    func testSharedOSWAttributeTagSerializerPrefixesCalculatedTags() {
        let tags = OSWAttributeTagSerializer.tags(
            from: [.width: .length(Measurement(value: 39.370_078_74, unit: UnitLength.inches))],
            isCalculated: true
        )

        XCTAssertEqual(
            tags["\(APIConstants.TagKeys.calculatedTagPrefix):\(AccessibilityFeatureAttribute.width.osmTagKey)"],
            "1.00"
        )
        XCTAssertNil(tags[AccessibilityFeatureAttribute.width.osmTagKey])
    }

    func testOSWPointTagsUseCanonicalValuesAndOmitInvalidValues() {
        let point = OSWPoint(
            id: "test", version: "1", oswElementClass: .BareNode,
            latitude: 0, longitude: 0,
            attributeValues: [
                .surfaceDisruptionArea: .area(
                    Measurement(value: 10.763_910_416_7, unit: UnitArea.squareFeet)
                ),
                .surfaceDisruption: nil,
                .width: .number(.nan)
            ],
            calculatedAttributeValues: [.surfaceDisruption: .number(1.234)],
            experimentalAttributeValues: [:]
        )

        XCTAssertEqual(point.tags[AccessibilityFeatureAttribute.surfaceDisruptionArea.osmTagKey], "1.00")
        XCTAssertNil(point.tags[AccessibilityFeatureAttribute.surfaceDisruption.osmTagKey])
        XCTAssertNil(point.tags[AccessibilityFeatureAttribute.width.osmTagKey])
        XCTAssertEqual(
            point.tags["\(APIConstants.TagKeys.calculatedTagPrefix):\(AccessibilityFeatureAttribute.surfaceDisruption.osmTagKey)"],
            "1.23"
        )
    }

    func testMeasurementUnitChoicesMapToFoundationUnits() {
        XCTAssertEqual(LengthUnitChoice.allCases.map(\.unit), [.meters, .feet, .inches])
        XCTAssertEqual(
            AreaUnitChoice.allCases.map(\.unit),
            [.squareMeters, .squareFeet, .squareInches]
        )
        XCTAssertEqual(AngleUnitChoice.allCases.map(\.unit), [.degrees, .radians])
    }

    func testMeasurementUnitChoicesHaveStablePersistenceIdentifiers() throws {
        XCTAssertEqual(LengthUnitChoice.allCases.map(\.rawValue), ["meters", "feet", "inches"])
        XCTAssertEqual(
            AreaUnitChoice.allCases.map(\.rawValue),
            ["squareMeters", "squareFeet", "squareInches"]
        )
        XCTAssertEqual(AngleUnitChoice.allCases.map(\.rawValue), ["degrees", "radians"])

        let preferences = MeasurementUnitPreferences(
            length: .feet,
            area: .squareInches,
            angle: .radians
        )
        let encoded = try JSONEncoder().encode(preferences)
        XCTAssertEqual(
            try JSONDecoder().decode(MeasurementUnitPreferences.self, from: encoded),
            preferences
        )
    }

    func testMeasurementUnitChoicesProvideReadableSettingsLabels() {
        XCTAssertEqual(LengthUnitChoice.meters.settingsLabel, "Meters (m)")
        XCTAssertEqual(LengthUnitChoice.feet.settingsLabel, "Feet (ft)")
        XCTAssertEqual(LengthUnitChoice.inches.settingsLabel, "Inches (in)")

        XCTAssertEqual(AreaUnitChoice.squareMeters.settingsLabel, "Square meters (m²)")
        XCTAssertEqual(AreaUnitChoice.squareFeet.settingsLabel, "Square feet (ft²)")
        XCTAssertEqual(AreaUnitChoice.squareInches.settingsLabel, "Square inches (in²)")

        XCTAssertEqual(AngleUnitChoice.degrees.settingsLabel, "Degrees (°)")
        XCTAssertEqual(AngleUnitChoice.radians.settingsLabel, "Radians (rad)")
    }

    func testMeasurementUnitDefaultsAndCanonicalUnits() {
        XCTAssertEqual(MeasurementUnitPreferences.default, MeasurementUnitPreferences(
            length: .meters,
            area: .squareMeters,
            angle: .degrees
        ))
        XCTAssertEqual(PointNMapConstants.MeasurementUnits.canonicalLengthUnit, .meters)
        XCTAssertEqual(PointNMapConstants.MeasurementUnits.canonicalAreaUnit, .squareMeters)
        XCTAssertEqual(PointNMapConstants.MeasurementUnits.canonicalAngleUnit, .degrees)
    }

    func testAttributeResolvesSelectedUnitAndDisplayName() {
        let preferences = MeasurementUnitPreferences(
            length: .feet,
            area: .squareInches,
            angle: .radians
        )

        XCTAssertEqual(AccessibilityFeatureAttribute.width.unit(using: preferences)?.symbol, "ft")
        XCTAssertEqual(
            AccessibilityFeatureAttribute.surfaceDisruptionArea.unit(using: preferences)?.symbol,
            UnitArea.squareInches.symbol
        )
        XCTAssertEqual(AccessibilityFeatureAttribute.runningSlope.unit(using: preferences)?.symbol, "rad")
        XCTAssertNil(AccessibilityFeatureAttribute.surfaceDisruption.unit(using: preferences))
        XCTAssertEqual(AccessibilityFeatureAttribute.width.displayName(using: preferences), "Width (ft)")
        XCTAssertEqual(AccessibilityFeatureAttribute.surfaceDisruption.displayName(using: preferences), "Surface Disruption")
    }

    func testMeasurementValuesConvertForDisplayWithoutMutatingOriginal() throws {
        let preferences = MeasurementUnitPreferences(
            length: .feet,
            area: .squareFeet,
            angle: .radians
        )
        let original = AccessibilityFeatureAttribute.Value.length(
            Measurement(value: 1, unit: UnitLength.meters)
        )
        let displayed = original.convertedForDisplay(using: preferences)

        guard case .length(let originalMeasurement) = original,
              case .length(let displayedMeasurement) = displayed else {
            return XCTFail("Expected length measurements")
        }
        XCTAssertEqual(originalMeasurement.unit, .meters)
        XCTAssertEqual(originalMeasurement.value, 1, accuracy: 0.000_000_1)
        XCTAssertEqual(displayedMeasurement.unit, .feet)
        XCTAssertEqual(displayedMeasurement.value, 3.280_839_895, accuracy: 0.000_000_1)
        XCTAssertEqual(
            try XCTUnwrap(original.displayNumericValue(using: preferences)),
            3.280_839_895,
            accuracy: 0.000_000_1
        )
    }

    func testPreferenceAwareNumericInputPreservesPhysicalQuantities() throws {
        let preferences = MeasurementUnitPreferences(
            length: .inches,
            area: .squareFeet,
            angle: .radians
        )
        let length = try XCTUnwrap(
            AccessibilityFeatureAttribute.width.value(from: 39.370_078_74, using: preferences)
        )
        let area = try XCTUnwrap(
            AccessibilityFeatureAttribute.surfaceDisruptionArea.value(
                from: 10.763_910_416_7,
                using: preferences
            )
        )
        let angle = try XCTUnwrap(
            AccessibilityFeatureAttribute.runningSlope.value(from: .pi, using: preferences)
        )

        XCTAssertEqual(try XCTUnwrap(length.canonicalNumericValue), 1, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(area.canonicalNumericValue), 1, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(angle.canonicalNumericValue), 180, accuracy: 0.000_000_1)
        XCTAssertEqual(
            try XCTUnwrap(length.displayNumericValue(using: preferences)),
            39.370_078_74,
            accuracy: 0.000_000_1
        )
        XCTAssertEqual(
            try XCTUnwrap(area.displayNumericValue(using: preferences)),
            10.763_910_416_7,
            accuracy: 0.000_000_1
        )
        XCTAssertEqual(
            try XCTUnwrap(angle.displayNumericValue(using: preferences)),
            .pi,
            accuracy: 0.000_000_1
        )
        XCTAssertEqual(
            AccessibilityFeatureAttribute.surfaceDisruption.value(from: 4.5, using: preferences),
            .number(4.5)
        )
        XCTAssertNil(AccessibilityFeatureAttribute.surfaceIntegrity.value(from: 1, using: preferences))
    }

    func testDefaultNumericInputRetainsCanonicalBehavior() throws {
        let length = try XCTUnwrap(AccessibilityFeatureAttribute.width.value(from: 1.25))
        let area = try XCTUnwrap(
            AccessibilityFeatureAttribute.surfaceDisruptionArea.value(from: 2.5)
        )
        let angle = try XCTUnwrap(AccessibilityFeatureAttribute.runningSlope.value(from: 90))

        XCTAssertEqual(try XCTUnwrap(length.canonicalNumericValue), 1.25)
        XCTAssertEqual(try XCTUnwrap(area.canonicalNumericValue), 2.5)
        XCTAssertEqual(try XCTUnwrap(angle.canonicalNumericValue), 90)
    }

    func testFinalAttributeRoundingLeavesNonnumericValuesUnchanged() {
        let flag = AccessibilityFeatureAttribute.Value.flag(true)
        let category = AccessibilityFeatureAttribute.Value.categorical(
            AnyCategoricalValue(SurfaceIntegrityStatus.moderate)
        )

        XCTAssertEqual(flag.roundedForFinalAttribute(), flag)
        XCTAssertEqual(category.roundedForFinalAttribute(), category)
    }

    func testSetterPreservesCalculatedPrecisionAndRoundsFinalValue() throws {
        let feature = try makeEditableFeature()
        let rawValue = AccessibilityFeatureAttribute.Value.number(2.117257)

        try feature.setAttributeValue(
            rawValue,
            for: .surfaceDisruption,
            isCalculated: true,
            isFinal: true
        )

        let calculated = try XCTUnwrap(
            feature.calculatedAttributeValues[.surfaceDisruption] ?? nil
        )
        let final = try XCTUnwrap(
            feature.attributeValues[.surfaceDisruption] ?? nil
        )
        XCTAssertEqual(calculated, rawValue)
        XCTAssertEqual(final.canonicalNumericValue, 2.1173)
    }

    func testSetterAppliesPrecisionOnlyToRequestedStorage() throws {
        let calculatedOnlyFeature = try makeEditableFeature()
        let finalOnlyFeature = try makeEditableFeature()
        let rawValue = AccessibilityFeatureAttribute.Value.number(2.117257)

        try calculatedOnlyFeature.setAttributeValue(
            rawValue,
            for: .surfaceDisruption,
            isCalculated: true,
            isFinal: false
        )
        try finalOnlyFeature.setAttributeValue(
            rawValue,
            for: .surfaceDisruption,
            isCalculated: false,
            isFinal: true
        )

        XCTAssertEqual(
            calculatedOnlyFeature.calculatedAttributeValues[.surfaceDisruption] ?? nil,
            rawValue
        )
        XCTAssertNil(calculatedOnlyFeature.attributeValues[.surfaceDisruption] ?? nil)
        XCTAssertNil(finalOnlyFeature.calculatedAttributeValues[.surfaceDisruption] ?? nil)
        let finalOnlyValue = try XCTUnwrap(
            finalOnlyFeature.attributeValues[.surfaceDisruption] ?? nil
        )
        XCTAssertEqual(finalOnlyValue.canonicalNumericValue, 2.1173)
    }

    func testReconstructionInitializerPreservesHistoricalFinalPrecision() throws {
        let rawValue = AccessibilityFeatureAttribute.Value.number(2.117257)
        let feature = try makeEditableFeature(
            attributeValues: [.surfaceDisruption: rawValue]
        )

        XCTAssertEqual(feature.attributeValues[.surfaceDisruption] ?? nil, rawValue)
    }

    func testNumericEstimateUsesSelectedDisplayUnitWithoutMutatingMeasurement() throws {
        let original = AccessibilityFeatureAttribute.Value.length(
            Measurement(value: 1, unit: UnitLength.meters)
        )
        let preferences = MeasurementUnitPreferences(
            length: .feet,
            area: .squareMeters,
            angle: .degrees
        )

        let estimate = try XCTUnwrap(
            annotationFeatureDetailNumericEstimate(
                original,
                using: preferences
            )
        )

        XCTAssertEqual(estimate, 3.280_839_895, accuracy: 0.000_000_1)
        XCTAssertEqual(
            try XCTUnwrap(original.canonicalNumericValue),
            1,
            accuracy: 0.000_000_1
        )
    }

    func testEditorInputUsesSelectedDisplayUnit() throws {
        let preferences = MeasurementUnitPreferences(
            length: .inches,
            area: .squareFeet,
            angle: .radians
        )

        let length = try XCTUnwrap(
            annotationFeatureDetailValue(
                39.370_078_74,
                for: .width,
                using: preferences
            )
        )
        let area = try XCTUnwrap(
            annotationFeatureDetailValue(
                10.763_910_416_7,
                for: .surfaceDisruptionArea,
                using: preferences
            )
        )
        let angle = try XCTUnwrap(
            annotationFeatureDetailValue(
                .pi,
                for: .runningSlope,
                using: preferences
            )
        )

        XCTAssertEqual(try XCTUnwrap(length.canonicalNumericValue), 1, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(area.canonicalNumericValue), 1, accuracy: 0.000_000_1)
        XCTAssertEqual(try XCTUnwrap(angle.canonicalNumericValue), 180, accuracy: 0.000_000_1)
    }

    func testNumericEstimateCanBeRestoredWhenCurrentValueIsMissing() {
        XCTAssertTrue(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: nil,
            calculatedValue: .number(2.2)
        ))
    }

    func testNonnumericEstimateCannotBeRestored() {
        XCTAssertFalse(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.2),
            calculatedValue: .flag(true)
        ))
    }

    func testNonfiniteEstimateIsUnavailableAndCannotBeRestored() {
        XCTAssertNil(annotationFeatureDetailNumericEstimate(.number(.nan)))
        XCTAssertNil(annotationFeatureDetailNumericEstimate(.number(.infinity)))
        XCTAssertFalse(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(.nan),
            calculatedValue: .number(.nan)
        ))
    }

    func testSelectedNumericEstimateCannotBeRestoredAgain() {
        XCTAssertFalse(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.2),
            calculatedValue: .number(2.2)
        ))
    }

    func testRoundedCalculatedEstimateCannotBeRestoredAgain() {
        XCTAssertFalse(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.1173),
            calculatedValue: .number(2.117257)
        ))
    }

    func testMateriallyDifferentCalculatedEstimateCanBeRestored() {
        XCTAssertTrue(annotationFeatureDetailCanUseEstimate(
            attribute: .surfaceDisruption,
            currentValue: .number(2.1174),
            calculatedValue: .number(2.117257)
        ))
    }

    func testLineSelectionCoordinateUsesPathLengthMidpoint() throws {
        let coordinate = try XCTUnwrap(OSWElementMapSelectionGeometry.lineSelectionCoordinate(for: [
            CLLocationCoordinate2D(latitude: 0, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.001),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.003)
        ]))

        XCTAssertEqual(coordinate.latitude, 0, accuracy: 0.000_001)
        XCTAssertEqual(coordinate.longitude, 0.0015, accuracy: 0.000_01)
    }

    func testPolygonSelectionCoordinateStaysInsideConcavePolygon() throws {
        let coordinates = [
            CLLocationCoordinate2D(latitude: 0, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.004),
            CLLocationCoordinate2D(latitude: 0.001, longitude: 0.001),
            CLLocationCoordinate2D(latitude: 0.004, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0)
        ]

        let coordinate = try XCTUnwrap(
            OSWElementMapSelectionGeometry.polygonSelectionCoordinate(for: coordinates)
        )

        XCTAssertTrue(LocationHelpers.MKDistanceHelpers.checkPointInsidePolygon(
            srcPoint: MKMapPoint(coordinate),
            polygonPoints: coordinates.dropLast().map(MKMapPoint.init)
        ))
    }

    func testVisibleMapRectUsesMinimumSpanForSingleCoordinate() throws {
        let location = pointLocation(latitude: 47.6, longitude: -122.3)

        let rect = try XCTUnwrap(OSWElementMapViewport.makeVisibleMapRect(
            candidates: [],
            capturedFeatureLocation: location
        ))

        XCTAssertGreaterThan(rect.width, 0)
        XCTAssertGreaterThan(rect.height, 0)
    }

    func testVisibleMapRectReturnsNilWithoutCoordinates() {
        XCTAssertNil(OSWElementMapViewport.makeVisibleMapRect(
            candidates: [],
            capturedFeatureLocation: LocationDetails(locations: [])
        ))
    }

    func testVisibleMapRectWrapsAcrossAntimeridian() throws {
        let featureClass = try featureClass(geometry: .point)
        let west = CLLocationCoordinate2D(latitude: 0, longitude: -179.999)
        let candidate = OSWElementCandidate(
            element: makePoint(id: "west", coordinate: west, featureClass: featureClass),
            locationDetails: pointLocation(latitude: west.latitude, longitude: west.longitude),
            mapPointDistance: 0,
            isCaptureMatched: false
        )

        let rect = try XCTUnwrap(OSWElementMapViewport.makeVisibleMapRect(
            candidates: [candidate],
            capturedFeatureLocation: pointLocation(latitude: 0, longitude: 179.999)
        ))

        XCTAssertLessThan(rect.width, MKMapSize.world.width / 100)
    }

    func testRelevantFeaturesFilterByDistanceAndSortDeterministically() throws {
        let featureClass = try featureClass(geometry: .point)
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mappingData = CurrentMappingData()
        let sameDistanceB = makePoint(
            id: "b",
            coordinate: offset(origin, northMeters: 5),
            featureClass: featureClass
        )
        let sameDistanceA = makePoint(
            id: "a",
            coordinate: offset(origin, northMeters: 5),
            featureClass: featureClass
        )
        let outside = makePoint(
            id: "outside",
            coordinate: offset(origin, northMeters: 75),
            featureClass: featureClass
        )
        mappingData.updateFeatures([sameDistanceB, outside, sameDistanceA], for: featureClass)

        let candidates = mappingData.getRelevantFeatures(
            to: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            featureClass: featureClass,
            captureId: nil,
            distanceThreshold: 50 * MKMapPointsPerMeterAtLatitude(origin.latitude)
        )

        XCTAssertEqual(candidates.map(\.id), ["a", "b"])
    }

    func testCaptureMatchedFeatureIsFirstAndDuplicateIdsAreRemoved() throws {
        let featureClass = try featureClass(geometry: .point)
        let captureId = UUID()
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mappingData = CurrentMappingData()
        let nearby = makePoint(
            id: "nearby",
            coordinate: offset(origin, northMeters: 5),
            featureClass: featureClass
        )
        let captureMatched = makePoint(
            id: "capture",
            coordinate: offset(origin, northMeters: 75),
            featureClass: featureClass,
            captureId: captureId
        )
        mappingData.updateFeatures([nearby, captureMatched], for: featureClass)
        mappingData.featuresMap[featureClass]?.append(captureMatched.id)

        let candidates = mappingData.getRelevantFeatures(
            to: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            featureClass: featureClass,
            captureId: captureId,
            distanceThreshold: 50 * MKMapPointsPerMeterAtLatitude(origin.latitude)
        )

        XCTAssertEqual(candidates.map(\.id), ["capture", "nearby"])
        XCTAssertTrue(candidates[0].isCaptureMatched)
    }

    func testRelevantLineCandidatePreservesCompleteReferenceOrder() throws {
        let featureClass = try featureClass(geometry: .linestring)
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let secondCoordinate = offset(origin, northMeters: 5)
        let mappingData = CurrentMappingData()
        let first = makePoint(id: "first", coordinate: origin, featureClass: featureClass)
        let second = makePoint(id: "second", coordinate: secondCoordinate, featureClass: featureClass)
        mappingData.points = [first.id: first, second.id: second]
        mappingData.updateFeatures([
            makeLine(id: "line", pointRefs: [first.id, second.id], featureClass: featureClass)
        ], for: featureClass)

        let candidate = try XCTUnwrap(mappingData.getRelevantFeatures(
            to: wayLocation([origin, secondCoordinate], isClosed: false),
            featureClass: featureClass,
            captureId: nil,
            distanceThreshold: 50 * MKMapPointsPerMeterAtLatitude(origin.latitude)
        ).first)

        XCTAssertEqual(candidate.locationDetails.locations.first?.coordinates.map(\.latitude), [
            first.latitude,
            second.latitude
        ])
    }

    func testRelevantWayCandidateIsExcludedWhenAnyNodeIsMissing() throws {
        let featureClass = try featureClass(geometry: .linestring)
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mappingData = CurrentMappingData()
        let first = makePoint(id: "first", coordinate: origin, featureClass: featureClass)
        mappingData.points[first.id] = first
        mappingData.updateFeatures([
            makeLine(id: "line", pointRefs: [first.id, "missing"], featureClass: featureClass)
        ], for: featureClass)

        let candidates = mappingData.getRelevantFeatures(
            to: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            featureClass: featureClass,
            captureId: nil
        )

        XCTAssertTrue(candidates.isEmpty)
    }

    func testPolygonSelectionCoordinateUsesInteriorPointForConvexPolygon() throws {
        let coordinates = [
            CLLocationCoordinate2D(latitude: 0, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.004),
            CLLocationCoordinate2D(latitude: 0.004, longitude: 0.004),
            CLLocationCoordinate2D(latitude: 0.004, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0)
        ]

        let coordinate = try XCTUnwrap(
            OSWElementMapSelectionGeometry.polygonSelectionCoordinate(for: coordinates)
        )

        XCTAssertTrue(LocationHelpers.MKDistanceHelpers.checkPointInsidePolygon(
            srcPoint: MKMapPoint(coordinate),
            polygonPoints: coordinates.dropLast().map(MKMapPoint.init)
        ))
    }

    func testDegeneratePolygonSelectionFallsBackToLineMidpoint() throws {
        let coordinates = [
            CLLocationCoordinate2D(latitude: 0, longitude: 0),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.002),
            CLLocationCoordinate2D(latitude: 0, longitude: 0.004)
        ]

        let coordinate = try XCTUnwrap(
            OSWElementMapSelectionGeometry.polygonSelectionCoordinate(for: coordinates)
        )

        XCTAssertEqual(coordinate.latitude, 0, accuracy: 0.000_001)
        XCTAssertEqual(coordinate.longitude, 0.002, accuracy: 0.000_01)
    }

    func testRelevantPolygonCandidatePreservesCompleteReferenceOrder() throws {
        let featureClass = try featureClass(geometry: .polygon)
        let coordinates = [
            CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321),
            CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3320),
            CLLocationCoordinate2D(latitude: 47.6063, longitude: -122.3320)
        ]
        let points = coordinates.enumerated().map {
            makePoint(id: "polygon-point-\($0.offset)", coordinate: $0.element, featureClass: featureClass)
        }
        let mappingData = CurrentMappingData()
        mappingData.points = Dictionary(uniqueKeysWithValues: points.map { ($0.id, $0) })
        let polygon = makePolygon(
            id: "polygon",
            pointRefs: points.map(\.id),
            featureClass: featureClass
        )
        mappingData.updateFeatures([polygon], for: featureClass)

        let candidate = try XCTUnwrap(mappingData.getRelevantFeatures(
            to: wayLocation(coordinates + [coordinates[0]], isClosed: true),
            featureClass: featureClass,
            captureId: nil
        ).first)

        XCTAssertEqual(
            candidate.locationDetails.locations.first?.coordinates.map(\.longitude),
            [coordinates[0].longitude, coordinates[1].longitude, coordinates[2].longitude, coordinates[0].longitude]
        )
    }

    func testRelevantPolygonCandidateIsExcludedWhenNodeIsMissing() throws {
        let featureClass = try featureClass(geometry: .polygon)
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mappingData = CurrentMappingData()
        let first = makePoint(id: "first", coordinate: origin, featureClass: featureClass)
        let second = makePoint(
            id: "second",
            coordinate: offset(origin, northMeters: 2),
            featureClass: featureClass
        )
        mappingData.points = [first.id: first, second.id: second]
        mappingData.updateFeatures([
            makePolygon(
                id: "polygon",
                pointRefs: [first.id, second.id, "missing"],
                featureClass: featureClass
            )
        ], for: featureClass)

        XCTAssertTrue(mappingData.getRelevantFeatures(
            to: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            featureClass: featureClass,
            captureId: nil
        ).isEmpty)
    }

    func testRelevantPolygonCandidateRequiresThreeDistinctCoordinates() throws {
        let featureClass = try featureClass(geometry: .polygon)
        let origin = CLLocationCoordinate2D(latitude: 47.6062, longitude: -122.3321)
        let mappingData = CurrentMappingData()
        let positiveZero = makePoint(
            id: "positive-zero",
            coordinate: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            featureClass: featureClass
        )
        let negativeZero = makePoint(
            id: "negative-zero",
            coordinate: CLLocationCoordinate2D(latitude: -0.0, longitude: -0.0),
            featureClass: featureClass
        )
        let second = makePoint(id: "second", coordinate: origin, featureClass: featureClass)
        mappingData.points = [
            positiveZero.id: positiveZero,
            negativeZero.id: negativeZero,
            second.id: second
        ]
        mappingData.updateFeatures([
            makePolygon(
                id: "polygon",
                pointRefs: [positiveZero.id, negativeZero.id, second.id],
                featureClass: featureClass
            )
        ], for: featureClass)

        XCTAssertTrue(mappingData.getRelevantFeatures(
            to: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            featureClass: featureClass,
            captureId: nil
        ).isEmpty)
    }

    func testIsExistingRequestClearsStaleSelectionWhenLocationIsMissing() throws {
        let featureClass = try featureClass(geometry: .point)
        let oldPoint = makePoint(
            id: "old",
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            featureClass: featureClass
        )
        let feature = makeMappedFeature(
            featureClass: featureClass,
            isExisting: true,
            oswElement: oldPoint
        )

        AttributeEstimationPipeline().processIsExistingRequest(
            deviceLocation: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            mappingData: CurrentMappingData(),
            accessibilityFeature: feature
        )

        XCTAssertFalse(feature.isExisting)
        XCTAssertNil(feature.oswElement)
        XCTAssertTrue(feature.relevantOSWElements.isEmpty)
    }

    func testIsExistingRequestClearsStaleSelectionWhenNoCandidatesExist() throws {
        let featureClass = try featureClass(geometry: .point)
        let origin = CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3)
        let oldPoint = makePoint(id: "old", coordinate: origin, featureClass: featureClass)
        let feature = makeMappedFeature(
            featureClass: featureClass,
            locationDetails: pointLocation(latitude: origin.latitude, longitude: origin.longitude),
            isExisting: true,
            oswElement: oldPoint
        )

        AttributeEstimationPipeline().processIsExistingRequest(
            deviceLocation: origin,
            mappingData: CurrentMappingData(),
            accessibilityFeature: feature
        )

        XCTAssertFalse(feature.isExisting)
        XCTAssertNil(feature.oswElement)
        XCTAssertTrue(feature.relevantOSWElements.isEmpty)
    }

    func testIsExistingRequestUsesFirstCandidateWhenPolicyPrefersExisting() throws {
        guard let featureClass = AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first(where: {
            $0.kind.oswPolicy.oswElementClass.geometry == .point
                && $0.kind.oswPolicy.isExistingFirst
        }) else {
            throw XCTSkip("No point feature class prefers an existing OSW element.")
        }
        let origin = CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3)
        let candidate = makePoint(id: "candidate", coordinate: origin, featureClass: featureClass)
        let mappingData = CurrentMappingData()
        mappingData.updateFeatures([candidate], for: featureClass)
        let feature = makeMappedFeature(
            featureClass: featureClass,
            locationDetails: pointLocation(latitude: origin.latitude, longitude: origin.longitude)
        )

        AttributeEstimationPipeline().processIsExistingRequest(
            deviceLocation: origin,
            mappingData: mappingData,
            accessibilityFeature: feature
        )

        XCTAssertEqual(feature.relevantOSWElements.map(\.id), [candidate.id])
        XCTAssertTrue(feature.isExisting)
        XCTAssertEqual(feature.oswElement?.id, candidate.id)
    }

    func testExistingOSWElementSelectionUpdatesFeatureAtomically() throws {
        let featureClass = try featureClass(geometry: .point)
        let feature = makeMappedFeature(featureClass: featureClass)
        let point = makePoint(
            id: "selected-point",
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            featureClass: featureClass
        )
        feature.setRelevantOSWElements([
            OSWElementCandidate(
                element: point,
                locationDetails: pointLocation(latitude: point.latitude, longitude: point.longitude),
                mapPointDistance: 10,
                isCaptureMatched: false
            )
        ])

        try feature.applyOSWElementSelection(.existingElement(id: point.id))

        XCTAssertTrue(feature.isExisting)
        XCTAssertEqual(feature.oswElement?.id, point.id)
    }

    func testNewOSWElementSelectionClearsPreviouslySelectedElement() throws {
        let featureClass = try featureClass(geometry: .point)
        let point = makePoint(
            id: "old-point",
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            featureClass: featureClass
        )
        let feature = makeMappedFeature(featureClass: featureClass, isExisting: true, oswElement: point)

        try feature.applyOSWElementSelection(.newElement)

        XCTAssertFalse(feature.isExisting)
        XCTAssertNil(feature.oswElement)
    }

    func testUnknownOSWElementSelectionPreservesFeatureState() throws {
        let featureClass = try featureClass(geometry: .point)
        let point = makePoint(
            id: "old-point",
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            featureClass: featureClass
        )
        let feature = makeMappedFeature(featureClass: featureClass, isExisting: true, oswElement: point)

        XCTAssertThrowsError(try feature.applyOSWElementSelection(.existingElement(id: "missing")))
        XCTAssertTrue(feature.isExisting)
        XCTAssertEqual(feature.oswElement?.id, point.id)
    }

    func testGeometryMismatchedOSWElementSelectionPreservesFeatureState() throws {
        let pointFeatureClass = try featureClass(geometry: .point)
        let lineFeatureClass = try featureClass(geometry: .linestring)
        let oldPoint = makePoint(
            id: "old-point",
            coordinate: CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
            featureClass: pointFeatureClass
        )
        let line = OSWLineString(
            id: "line",
            version: "1",
            oswElementClass: lineFeatureClass.kind.oswPolicy.oswElementClass,
            attributeValues: [:],
            experimentalAttributeValues: [:],
            pointRefs: ["a", "b"]
        )
        let feature = makeMappedFeature(
            featureClass: pointFeatureClass,
            isExisting: true,
            oswElement: oldPoint
        )
        feature.setRelevantOSWElements([
            OSWElementCandidate(
                element: line,
                locationDetails: LocationDetails(locations: [
                    LocationElement(
                        coordinates: [
                            CLLocationCoordinate2D(latitude: 47.6, longitude: -122.3),
                            CLLocationCoordinate2D(latitude: 47.6001, longitude: -122.3)
                        ],
                        isWay: true,
                        isClosed: false
                    )
                ]),
                mapPointDistance: 10,
                isCaptureMatched: false
            )
        ])

        XCTAssertThrowsError(try feature.applyOSWElementSelection(.existingElement(id: line.id)))
        XCTAssertTrue(feature.isExisting)
        XCTAssertEqual(feature.oswElement?.id, oldPoint.id)
    }

    func testPrerequisiteCacheReusesDamageDetectionResults() throws {
        var cache = AttributeEstimationPipeline.PrerequisiteCache()
        var computationCount = 0
        let expected = [DamageDetectionResult(
            boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4),
            confidence: 0.8,
            label: "damage"
        )]

        let first = cache.getOrCompute(\.damageDetectionResults) {
            computationCount += 1
            return expected
        }
        let second = cache.getOrCompute(\.damageDetectionResults) {
            computationCount += 1
            return []
        }

        XCTAssertEqual(first, expected)
        XCTAssertEqual(second, expected)
        XCTAssertEqual(computationCount, 1)
    }

    func testCustomOSWFieldPreservesMetadata() {
        let field = OSWField.custom("Temporary walkway", "highway")
        print("Osm Tag Key: ", field.osmTagKey)

        XCTAssertEqual(field.description, "Temporary walkway")
        XCTAssertEqual(field.osmTagKey, "highway")
    }

    func testSlidingWindowGridUsesPlaneCoordinatesAndIJOrdering() throws {
        let result = try SurfaceIntegrityProcessor.computeGridIndices(
            meshCentroids: [SIMD3<Float>(0.01, 0.01, 0), SIMD3<Float>(0.20, 0.10, 0)],
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            stride: 0.09
        )

        XCTAssertEqual(result.gridOriginU, 0, accuracy: 0.000_001)
        XCTAssertEqual(result.gridOriginV, 0, accuracy: 0.000_001)
        XCTAssertEqual(result.gridShape, SIMD2<Int32>(3, 2))
        XCTAssertEqual(result.gridIndices, [
            SIMD2<Int32>(0, 0), SIMD2<Int32>(0, 1),
            SIMD2<Int32>(1, 0), SIMD2<Int32>(1, 1),
            SIMD2<Int32>(2, 0), SIMD2<Int32>(2, 1)
        ])
        XCTAssertEqual(result.uvCoordinates[1].x, 0.20, accuracy: 0.000_001)
        XCTAssertEqual(result.uvCoordinates[1].y, 0.10, accuracy: 0.000_001)
    }

    func testSlidingWindowGridSnapsNegativeOriginsDownToStrideBoundary() throws {
        let result = try SurfaceIntegrityProcessor.computeGridIndices(
            meshCentroids: [SIMD3<Float>(-0.01, -0.10, 0)],
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            stride: 0.09
        )

        XCTAssertEqual(result.gridOriginU, -0.09, accuracy: 0.000_001)
        XCTAssertEqual(result.gridOriginV, -0.18, accuracy: 0.000_001)
    }

    func testSlidingWindowBoundsConvertPlaneCoordinatesToWorldCorners() throws {
        let result = try SurfaceIntegrityProcessor.computeGridBounds(
            gridIndices: [SIMD2<Int32>(1, 2)],
            gridOriginU: 0,
            gridOriginV: 0,
            planeOrigin: SIMD3<Float>(10, 20, 30),
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 0, 1),
            cellSize: 0.27,
            stride: 0.09
        )

        XCTAssertEqual(result.bounds[0].minU, 0.09, accuracy: 0.000_001)
        XCTAssertEqual(result.bounds[0].maxU, 0.36, accuracy: 0.000_001)
        XCTAssertEqual(result.bounds[0].minV, 0.18, accuracy: 0.000_001)
        XCTAssertEqual(result.bounds[0].maxV, 0.45, accuracy: 0.000_001)
        let expectedCorners = [
            SIMD3<Float>(10.09, 20, 30.18),
            SIMD3<Float>(10.36, 20, 30.18),
            SIMD3<Float>(10.36, 20, 30.45),
            SIMD3<Float>(10.09, 20, 30.45)
        ]
        for (actual, expected) in zip(result.bounds3D[0], expectedCorners) {
            XCTAssertEqual(actual.x, expected.x, accuracy: 0.000_001)
            XCTAssertEqual(actual.y, expected.y, accuracy: 0.000_001)
            XCTAssertEqual(actual.z, expected.z, accuracy: 0.000_001)
        }
    }

    func testSlidingWindowMembershipUsesHalfOpenBounds() throws {
        let grid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(0.27, 0, 0)],
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            cellSize: 0.27,
            stride: 0.09
        )

        XCTAssertEqual(grid.gridShape, SIMD2<Int32>(4, 1))
        guard let firstMembership = grid.windowToMeshIndices.first,
              let lastMembership = grid.windowToMeshIndices.last else {
            XCTFail("Expected the grid to contain windows")
            return
        }
        XCTAssertEqual(firstMembership, [0])
        XCTAssertEqual(lastMembership, [1])
    }

    func testSlidingWindowGridCSRDescribesEachWindowMembershipRange() throws {
        let grid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(0.27, 0, 0)],
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            cellSize: 0.27,
            stride: 0.09
        )

        XCTAssertEqual(grid.membershipCSR.windowOffsets, [0, 1, 2, 3, 4])
        XCTAssertEqual(grid.membershipCSR.meshIndices, [0, 1, 1, 1])
        XCTAssertEqual(grid.membershipCSR.windowCount, 4)
        XCTAssertEqual(grid.membershipCSR.membershipCount, 4)
    }

    func testMetalSlidingWindowMembershipCountsAndCPUOffsetsMatchCPUGrid() throws {
        let centroids = [
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.089_999, 0.09, 0),
            SIMD3<Float>(0.09, 0.18, 0),
            SIMD3<Float>(0.269_999, 0.27, 0),
            SIMD3<Float>(0.27, 0.36, 0)
        ]
        let indexResult = try SurfaceIntegrityProcessor.computeGridIndices(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            stride: 0.09
        )
        let cpuGrid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            cellSize: 0.27,
            stride: 0.09
        )
        let processor = try SurfaceIntegrityProcessor()

        let result = try processor.computeSlidingWindowMembershipCounts(
            uvCoordinates: indexResult.uvCoordinates,
            gridOriginU: indexResult.gridOriginU,
            gridOriginV: indexResult.gridOriginV,
            gridShape: indexResult.gridShape,
            cellSize: 0.27,
            stride: 0.09
        )
        let expectedCounts = zip(
            cpuGrid.membershipCSR.windowOffsets,
            cpuGrid.membershipCSR.windowOffsets.dropFirst()
        ).map { $1 - $0 }

        XCTAssertEqual(result.windowCounts, expectedCounts)
        XCTAssertEqual(result.windowOffsets, cpuGrid.membershipCSR.windowOffsets)
        XCTAssertEqual(result.membershipCount, cpuGrid.membershipCSR.membershipCount)
    }

    func testMetalSlidingWindowScatterMatchesSortedCPUMemberships() throws {
        var state: UInt64 = 0x51CA_77E2
        var centroids = (0..<1_000).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let u = Float(state & 0xFFFF) / Float(UInt16.max) * 1.8 - 0.45
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let v = Float(state & 0xFFFF) / Float(UInt16.max) * 1.35 - 0.27
            return SIMD3<Float>(u, v, 0)
        }
        centroids.append(contentsOf: [
            SIMD3<Float>(-0.45, -0.27, 0),
            SIMD3<Float>(-0.000_001, 0, 0),
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.089_999, 0.09, 0),
            SIMD3<Float>(0.09, 0.18, 0),
            SIMD3<Float>(0.269_999, 0.27, 0),
            SIMD3<Float>(0.27, 0.36, 0)
        ])
        let indexResult = try SurfaceIntegrityProcessor.computeGridIndices(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            stride: 0.09
        )
        let cpuGrid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            cellSize: 0.27,
            stride: 0.09
        )
        let processor = try SurfaceIntegrityProcessor()

        let gpuMembership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: indexResult.uvCoordinates,
            gridOriginU: indexResult.gridOriginU,
            gridOriginV: indexResult.gridOriginV,
            gridShape: indexResult.gridShape,
            cellSize: 0.27,
            stride: 0.09
        )
        let gpuCSR = try processor.materializeSlidingWindowMembershipForCPU(gpuMembership)
            .membershipCSR

        XCTAssertEqual(gpuCSR.windowOffsets, cpuGrid.membershipCSR.windowOffsets)
        XCTAssertEqual(gpuCSR.windowCount, cpuGrid.membershipCSR.windowCount)
        XCTAssertEqual(gpuCSR.membershipCount, cpuGrid.membershipCSR.membershipCount)
        for windowIndex in 0..<gpuCSR.windowCount {
            let cpuStart = Int(cpuGrid.membershipCSR.windowOffsets[windowIndex])
            let cpuEnd = Int(cpuGrid.membershipCSR.windowOffsets[windowIndex + 1])
            let gpuStart = Int(gpuCSR.windowOffsets[windowIndex])
            let gpuEnd = Int(gpuCSR.windowOffsets[windowIndex + 1])
            XCTAssertEqual(
                cpuGrid.membershipCSR.meshIndices[cpuStart..<cpuEnd].sorted(),
                gpuCSR.meshIndices[gpuStart..<gpuEnd].sorted(),
                "Membership mismatch for window \(windowIndex)"
            )
        }
    }

    func testMetalSlidingWindowGridMatchesCPUGridAfterDenseConversion() throws {
        let centroids = [
            SIMD3<Float>(-0.09, -0.09, 0),
            SIMD3<Float>(-0.000_001, 0, 0),
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.089_999, 0.09, 0),
            SIMD3<Float>(0.09, 0.18, 0),
            SIMD3<Float>(0.269_999, 0.27, 0),
            SIMD3<Float>(0.27, 0.36, 0)
        ]
        let processor = try SurfaceIntegrityProcessor()
        let cpuGrid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            includeEmptyWindows: false,
            minMeshPoints: 2
        )

        let gpuGrid = try processor.computeSlidingWindowGridUsingMetalMembership(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            includeEmptyWindows: false,
            minMeshPoints: 2
        )

        XCTAssertEqual(gpuGrid.gridIndices, cpuGrid.gridIndices)
        XCTAssertEqual(gpuGrid.gridBounds, cpuGrid.gridBounds)
        XCTAssertEqual(gpuGrid.predictionCellBounds, cpuGrid.predictionCellBounds)
        XCTAssertEqual(
            gpuGrid.windowToMeshIndices.map { $0.sorted() },
            cpuGrid.windowToMeshIndices.map { $0.sorted() }
        )
        XCTAssertEqual(gpuGrid.membershipCSR.windowOffsets, cpuGrid.membershipCSR.windowOffsets)
    }

    func testMetalSlidingWindowMembershipBuffersMaterializeCPUCSR() throws {
        let centroids = [
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.09, 0.09, 0),
            SIMD3<Float>(0.18, 0.18, 0)
        ]
        let indexResult = try SurfaceIntegrityProcessor.computeGridIndices(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            stride: 0.09
        )
        let processor = try SurfaceIntegrityProcessor()

        let gpuMembership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: indexResult.uvCoordinates,
            gridOriginU: indexResult.gridOriginU,
            gridOriginV: indexResult.gridOriginV,
            gridShape: indexResult.gridShape
        )
        let cpuCompatibility = try processor.materializeSlidingWindowMembershipForCPU(
            gpuMembership
        )
        let materialized = cpuCompatibility.membershipCSR
        let cpuGrid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0)
        )

        XCTAssertEqual(gpuMembership.windowCount, cpuGrid.membershipCSR.windowCount)
        XCTAssertEqual(gpuMembership.membershipCount, cpuGrid.membershipCSR.membershipCount)
        XCTAssertEqual(
            gpuMembership.windowOffsetsBuffer.length,
            MemoryLayout<UInt32>.stride * (gpuMembership.windowCount + 1)
        )
        XCTAssertEqual(
            gpuMembership.meshIndicesBuffer.length,
            MemoryLayout<UInt32>.stride * gpuMembership.membershipCount
        )
        XCTAssertEqual(materialized.windowOffsets, cpuGrid.membershipCSR.windowOffsets)
        XCTAssertEqual(
            cpuCompatibility.windowToMeshIndices.map { $0.sorted() },
            cpuGrid.windowToMeshIndices.map { $0.sorted() }
        )
        for windowIndex in 0..<materialized.windowCount {
            let materializedRange = Int(materialized.windowOffsets[windowIndex])..<Int(
                materialized.windowOffsets[windowIndex + 1]
            )
            let cpuRange = Int(cpuGrid.membershipCSR.windowOffsets[windowIndex])..<Int(
                cpuGrid.membershipCSR.windowOffsets[windowIndex + 1]
            )
            XCTAssertEqual(
                materialized.meshIndices[materializedRange].sorted(),
                cpuGrid.membershipCSR.meshIndices[cpuRange].sorted()
            )
        }
    }

    func testMetalSlidingWindowGridRetainsOriginalWindowMapping() throws {
        let centroids = [
            SIMD3<Float>(-0.09, -0.09, 0),
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.01, 0.01, 0),
            SIMD3<Float>(0.27, 0.36, 0)
        ]
        let processor = try SurfaceIntegrityProcessor()
        let unfiltered = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0)
        )

        let filtered = try processor.computeSlidingWindowGridUsingMetalMembership(
            meshCentroids: centroids,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            includeEmptyWindows: false,
            minMeshPoints: 2
        )

        XCTAssertNotNil(filtered.gpuMembership)
        XCTAssertEqual(filtered.retainedWindowIndices.count, filtered.gridIndices.count)
        XCTAssertEqual(
            filtered.retainedWindowIndices.map { unfiltered.gridIndices[$0] },
            filtered.gridIndices
        )
        XCTAssertEqual(filtered.gpuMembership?.windowCount, unfiltered.gridIndices.count)
    }

    func testInverseSlidingWindowMembershipMatchesReferenceWithFilteringAndBoundaries() throws {
        let centroids = [
            SIMD3<Float>(-0.09, -0.09, 0),
            SIMD3<Float>(-0.000_001, 0, 0),
            SIMD3<Float>(0, 0, 0),
            SIMD3<Float>(0.089_999, 0.09, 0),
            SIMD3<Float>(0.09, 0.18, 0),
            SIMD3<Float>(0.269_999, 0.27, 0),
            SIMD3<Float>(0.27, 0.36, 0)
        ]
        let arguments = (
            planeOrigin: SIMD3<Float>.zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0)
        )

        let inverse = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: arguments.planeOrigin,
            firstPlaneVector: arguments.firstPlaneVector,
            secondPlaneVector: arguments.secondPlaneVector,
            includeEmptyWindows: false,
            minMeshPoints: 2
        )
        let reference = try SurfaceIntegrityProcessor.computeSlidingWindowGridReference(
            meshCentroids: centroids,
            planeOrigin: arguments.planeOrigin,
            firstPlaneVector: arguments.firstPlaneVector,
            secondPlaneVector: arguments.secondPlaneVector,
            includeEmptyWindows: false,
            minMeshPoints: 2
        )

        XCTAssertEqual(inverse.gridIndices, reference.gridIndices)
        XCTAssertEqual(inverse.gridBounds, reference.gridBounds)
        XCTAssertEqual(inverse.windowToMeshIndices, reference.windowToMeshIndices)
        XCTAssertEqual(inverse.membershipCSR, reference.membershipCSR)
    }

    func testInverseSlidingWindowMembershipBenchmarkAgainstReference() throws {
        var state: UInt64 = 0x5EED
        let centroids = (0..<18_323).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let u = Float(state & 0xFFFF) / Float(UInt16.max) * 3.51
            state = state &* 6_364_136_223_846_793_005 &+ 1
            let v = Float(state & 0xFFFF) / Float(UInt16.max) * 2.52
            return SIMD3<Float>(u, v, 0)
        }
        let planeOrigin = SIMD3<Float>.zero
        let firstPlaneVector = SIMD3<Float>(1, 0, 0)
        let secondPlaneVector = SIMD3<Float>(0, 1, 0)

        let inverseStart = ProcessInfo.processInfo.systemUptime
        let inverse = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: centroids,
            planeOrigin: planeOrigin,
            firstPlaneVector: firstPlaneVector,
            secondPlaneVector: secondPlaneVector
        )
        let inverseDuration = ProcessInfo.processInfo.systemUptime - inverseStart

        let referenceStart = ProcessInfo.processInfo.systemUptime
        let reference = try SurfaceIntegrityProcessor.computeSlidingWindowGridReference(
            meshCentroids: centroids,
            planeOrigin: planeOrigin,
            firstPlaneVector: firstPlaneVector,
            secondPlaneVector: secondPlaneVector
        )
        let referenceDuration = ProcessInfo.processInfo.systemUptime - referenceStart

        XCTAssertEqual(inverse.gridIndices, reference.gridIndices)
        XCTAssertEqual(inverse.windowToMeshIndices, reference.windowToMeshIndices)
        XCTAssertEqual(inverse.membershipCSR, reference.membershipCSR)

        let inverseMilliseconds = inverseDuration * 1_000
        let referenceMilliseconds = referenceDuration * 1_000
        let speedup = referenceDuration / max(inverseDuration, .leastNonzeroMagnitude)
        print(
            "[GRID BENCHMARK] inverse_ms=\(inverseMilliseconds) "
                + "reference_ms=\(referenceMilliseconds) speedup=\(speedup) "
                + "polygons=\(centroids.count) windows=\(inverse.gridIndices.count) "
                + "memberships=\(inverse.membershipCSR.membershipCount)"
        )
    }

    func testSlidingWindowGridFiltersWindowsBelowMinimumMeshPointCount() throws {
        let grid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: [SIMD3<Float>(0, 0, 0), SIMD3<Float>(0.01, 0.01, 0)],
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            includeEmptyWindows: false,
            minMeshPoints: 2
        )

        XCTAssertEqual(grid.gridIndices, [SIMD2<Int32>(0, 0)])
        XCTAssertEqual(grid.windowToMeshIndices, [[0, 1]])
    }

    func testSlidingWindowGridBuildsCenteredPredictionCell() throws {
        let grid = try SurfaceIntegrityProcessor.computeSlidingWindowGrid(
            meshCentroids: [SIMD3<Float>(10, 20, 30)],
            planeOrigin: SIMD3<Float>(10, 20, 30),
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 0, 1),
            cellSize: 0.27,
            stride: 0.09,
            predictionCellSize: 0.09
        )

        XCTAssertEqual(grid.predictionCellSize, 0.09, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds[0].minU, 0.09, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds[0].maxU, 0.18, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds[0].minV, 0.09, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds[0].maxV, 0.18, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds3D[0][0].x, 10.09, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds3D[0][0].z, 30.09, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds3D[0][2].x, 10.18, accuracy: 0.000_001)
        XCTAssertEqual(grid.predictionCellBounds3D[0][2].z, 30.18, accuracy: 0.000_001)
    }

    func testPolygonProjectionToPlaneUsesPlaneBasis() {
        let result = SurfaceIntegrityProcessor.projectPolygonToPlane(
            [SIMD3<Float>(11, 20, 32), SIMD3<Float>(12, 20, 34)],
            planeOrigin: SIMD3<Float>(10, 20, 30),
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 0, 1)
        )

        XCTAssertEqual(result, [SIMD2<Float>(1, 2), SIMD2<Float>(2, 4)])
    }

    func testGridWindowProjectionProjectsEveryCorner() {
        let result = SurfaceIntegrityProcessor.projectGridWindowsToPlane(
            [[
                SIMD3<Float>(10, 20, 30),
                SIMD3<Float>(11, 20, 30),
                SIMD3<Float>(11, 20, 32),
                SIMD3<Float>(10, 20, 32)
            ]],
            planeOrigin: SIMD3<Float>(10, 20, 30),
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 0, 1)
        )

        XCTAssertEqual(result, [[
            SIMD2<Float>(0, 0), SIMD2<Float>(1, 0),
            SIMD2<Float>(1, 2), SIMD2<Float>(0, 2)
        ]])
    }

    func testPolygonOverlapUsesComparisonUnionWithoutDoubleCounting() {
        let base = rectangle(minX: 0, minY: 0, maxX: 2, maxY: 2)
        let comparisons = [
            rectangle(minX: 0, minY: 0, maxX: 1.5, maxY: 2),
            rectangle(minX: 0.5, minY: 0, maxX: 2, maxY: 2)
        ]

        let result = SurfaceIntegrityProcessor.checkOverlapBetweenPolygons(
            polygonBase: base,
            polygonsCompare: comparisons,
            severityCompare: [0.4, 0.8]
        )

        XCTAssertEqual(result.overlapRatio, 1, accuracy: 0.000_001)
        XCTAssertEqual(result.maximumSeverity, 0.8, accuracy: 0.000_001)
    }

    func testPolygonOverlapIgnoresSeverityOfNonIntersectingPolygon() {
        let result = SurfaceIntegrityProcessor.checkOverlapBetweenPolygons(
            polygonBase: rectangle(minX: 0, minY: 0, maxX: 1, maxY: 1),
            polygonsCompare: [
                rectangle(minX: 0.5, minY: 0, maxX: 1.5, maxY: 1),
                rectangle(minX: 2, minY: 2, maxX: 3, maxY: 3)
            ],
            severityCompare: [0.4, 0.99]
        )

        XCTAssertEqual(result.overlapRatio, 0.5, accuracy: 0.000_001)
        XCTAssertEqual(result.maximumSeverity, 0.4, accuracy: 0.000_001)
    }

    func testMeshSurfaceDetailsNormalizeNormalsAndDiscardInvalidRows() throws {
        let details = try SurfaceIntegrityProcessor.getSurfaceDetailsFromMesh(
            centroids: [SIMD3<Float>(1, 2, 3), SIMD3<Float>(4, 5, 6)],
            normals: [SIMD3<Float>(1, 0, 1), SIMD3<Float>(.nan, 0, 0)],
            areas: [0.2, 0.4],
            planeNormal: SIMD3<Float>(0, 0, 1)
        )

        XCTAssertEqual(details.count, 1)
        XCTAssertEqual(details[0].centroid, SIMD3<Float>(1, 2, 3))
        XCTAssertEqual(details[0].normal.x, sqrt(0.5), accuracy: 0.000_001)
        XCTAssertEqual(details[0].normal.z, sqrt(0.5), accuracy: 0.000_001)
        XCTAssertEqual(details[0].area, 0.2, accuracy: 0.000_001)
        XCTAssertEqual(details[0].angularDeviationDegrees, 45, accuracy: 0.000_01)
    }

    func testHeightResidualsPreserveSideOfPlane() {
        let details = [
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(0, 0, 3),
                normal: SIMD3<Float>(0, 0, 1),
                area: 1,
                angularDeviationDegrees: 0
            ),
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(0, 0, -1),
                normal: SIMD3<Float>(0, 0, 1),
                area: 1,
                angularDeviationDegrees: 0
            )
        ]

        let residuals = SurfaceIntegrityProcessor.calculateHeightResiduals(
            surfaceDetails: details,
            planeOrigin: SIMD3<Float>(0, 0, 1),
            planeNormal: SIMD3<Float>(0, 0, 1)
        )

        XCTAssertEqual(residuals, [2, -2])
    }

    func testSignedTiltMatchesPythonFeatureDefinition() throws {
        let details = [
            MeshSurfaceDetail(
                centroid: .zero,
                normal: SIMD3<Float>(1, 0, 1),
                area: 1,
                angularDeviationDegrees: 45
            )
        ]

        let tilt = try SurfaceIntegrityProcessor.calculateSignedTiltData(
            surfaceDetails: details,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            planeNormal: SIMD3<Float>(0, 0, 1)
        )

        XCTAssertEqual(tilt[0].tiltUDegrees, 45, accuracy: 0.000_01)
        XCTAssertEqual(tilt[0].tiltVDegrees, 0, accuracy: 0.000_01)
        XCTAssertEqual(tilt[0].tiltMagnitudeDegrees, 45, accuracy: 0.000_01)
    }

    func testWeightedPercentileMatchesNumPyInterpolation() {
        let percentile = SurfaceIntegrityProcessor.weightedPercentile(
            values: [0, 10],
            weights: [1, 3],
            percentile: 50
        )

        XCTAssertEqual(percentile, 10.0 / 3.0, accuracy: 0.000_001)
        XCTAssertEqual(
            SurfaceIntegrityProcessor.weightedPercentile(
                values: [0, 10],
                weights: [1, 3],
                percentile: 0
            ),
            0
        )
        XCTAssertEqual(
            SurfaceIntegrityProcessor.weightedPercentile(
                values: [0, 10],
                weights: [1, 3],
                percentile: 100
            ),
            10
        )
    }

    func testWindowFeaturesMatchConfiguredStatistics() throws {
        let details = [
            MeshSurfaceDetail(
                centroid: .zero,
                normal: SIMD3<Float>(0, 0, 1),
                area: 1,
                angularDeviationDegrees: 0
            ),
            MeshSurfaceDetail(
                centroid: .zero,
                normal: SIMD3<Float>(0, 0, 1),
                area: 3,
                angularDeviationDegrees: 10
            )
        ]
        let tilts = [
            SignedTiltData(tiltUDegrees: 3, tiltVDegrees: 4, tiltMagnitudeDegrees: 0),
            SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 12)
        ]

        let features = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: details,
            heightResiduals: [-1, 3],
            signedTiltData: tilts,
            heightFromGround: 1.25
        )

        XCTAssertEqual(features[.numberOfPolygons], 2)
        XCTAssertEqual(features[.totalSidewalkArea], 4)
        XCTAssertEqual(features[.averagePolygonArea], 2)
        XCTAssertEqual(features[.polygonDensity], 0.5)
        XCTAssertEqual(features[.heightFromGround], 1.25)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("normal_deviation_mean")], 5)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("normal_deviation_median")], 10.0 / 3.0, accuracy: 0.000_001)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("normal_deviation_proportion_above_5")], 0.75)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("height_residuals_std")], 2)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("height_residuals_absolute_mean")], 2)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("signed_tilt_magnitude_mean")], 8.5)
    }

    func testEmptyWindowFeaturesUsePlaceholders() throws {
        let features = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: [],
            heightResiduals: [],
            signedTiltData: [],
            heightFromGround: nil
        )

        XCTAssertEqual(features.values.count, SurfaceIntegrityFeatureConfiguration.pythonModelDefault.allColumns.count)
        for feature in SurfaceIntegrityFeatureConfiguration.pythonModelDefault.allColumns
            where feature != .heightFromGround {
            XCTAssertEqual(features[feature], 0)
        }
        XCTAssertTrue(features[.heightFromGround].isNaN)
    }

    func testWindowFeatureConfigurationGeneratesAndCalculatesSelectedColumns() throws {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .normalDeviation,
            label: "python_sync_test",
            centralTendencyFeatures: [.mean],
            percentileFeatures: [50],
            tailFeatures: [7.5],
            distributionShapeFeatures: [.entropy]
        )
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [group])
        let details = [
            MeshSurfaceDetail(
                centroid: .zero,
                normal: SIMD3<Float>(0, 0, 1),
                area: 1,
                angularDeviationDegrees: 5
            ),
            MeshSurfaceDetail(
                centroid: .zero,
                normal: SIMD3<Float>(0, 0, 1),
                area: 3,
                angularDeviationDegrees: 10
            )
        ]

        let features = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: details,
            heightResiduals: [0, 0],
            signedTiltData: [
                SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 90),
                SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 90)
            ],
            heightFromGround: 1,
            configuration: configuration
        )

        XCTAssertEqual(
            group.columns.map(\.rawValue),
            [
                "python_sync_test_mean",
                "python_sync_test_p50",
                "python_sync_test_proportion_above_7_5",
                "python_sync_test_entropy"
            ]
        )
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("python_sync_test_mean")], 7.5)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("python_sync_test_p50")], 20.0 / 3.0, accuracy: 0.000_001)
        XCTAssertEqual(features[SurfaceIntegrityWindowFeature("python_sync_test_proportion_above_7_5")], 0.75)
        XCTAssertNil(features.values[SurfaceIntegrityWindowFeature("python_sync_test_std")])
        XCTAssertEqual(features.orderedColumns, configuration.allColumns)
    }

    func testMeshWindowAnalysisKeepsFilteredPolygonIndicesAligned() throws {
        let processor = try SurfaceIntegrityProcessor()
        let meshContents = MeshContents(
            positions: [
                packed_float3(x: -1, y: -1, z: 0),
                packed_float3(x: -1, y: -1, z: 0),
                packed_float3(x: -1, y: -1, z: 0),
                packed_float3(x: 0.02, y: 0.02, z: 0),
                packed_float3(x: 0.05, y: 0.02, z: 0),
                packed_float3(x: 0.02, y: 0.05, z: 0),
                packed_float3(x: 0.11, y: 0.02, z: 0),
                packed_float3(x: 0.14, y: 0.02, z: 0),
                packed_float3(x: 0.11, y: 0.05, z: 0)
            ],
            indices: Array(0...8).map(UInt32.init),
            colorR8: 255,
            colorG8: 255,
            colorB8: 255
        )

        let result = try processor.analyzeMeshWindows(
            meshPolygons: meshContents.polygons,
            planeOrigin: .zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            planeNormal: SIMD3<Float>(0, 0, 1),
            damagePolygonsOnPlane: [
                rectangle(minX: 0, minY: 0, maxX: 0.27, maxY: 0.27)
            ],
            damageConfidenceScores: [0.8],
            heightFromGround: 1.5
        )

        XCTAssertEqual(result.windows.count, 2)
        XCTAssertEqual(result.windows[0].gridIndex, SIMD2<Int32>(0, 0))
        XCTAssertEqual(result.windows[0].surfaceDetailIndices, [0, 1])
        XCTAssertEqual(result.windows[1].surfaceDetailIndices, [1])
        XCTAssertEqual(result.windows[0].features[.numberOfPolygons], 2)
        XCTAssertEqual(result.windows[1].features[.numberOfPolygons], 1)
        XCTAssertEqual(result.windows[0].features[.heightFromGround], 1.5)
        XCTAssertEqual(result.windows[0].damageOverlapRatio, 1, accuracy: 0.000_001)
        XCTAssertEqual(result.windows[0].maximumDamageConfidence, 0.8, accuracy: 0.000_001)
        XCTAssertTrue(result.windows[0].hasSurfaceDisruption)
    }

    func testMeshWindowAnalysisRequiresDamageOverlapAboveQuarter() throws {
        let processor = try SurfaceIntegrityProcessor()
        let predictionModel = SurfaceIntegrityLogisticRegression(
            identifier: "quarter-overlap-test",
            schemaVersion: 1,
            terms: [.init(
                feature: .damageOverlapRatio,
                coefficient: 1,
                mean: 0.25,
                scale: 1,
                missingValue: 0
            )],
            intercept: 0,
            classificationThreshold: 0.500_000_1
        )
        let meshContents = MeshContents(
            positions: [
                packed_float3(x: 0.02, y: 0.02, z: 0),
                packed_float3(x: 0.05, y: 0.02, z: 0),
                packed_float3(x: 0.02, y: 0.05, z: 0)
            ],
            indices: [0, 1, 2],
            colorR8: 255,
            colorG8: 255,
            colorB8: 255
        )
        let commonArguments = (
            planeOrigin: SIMD3<Float>.zero,
            firstPlaneVector: SIMD3<Float>(1, 0, 0),
            secondPlaneVector: SIMD3<Float>(0, 1, 0),
            planeNormal: SIMD3<Float>(0, 0, 1)
        )

        let atThreshold = try processor.analyzeMeshWindows(
            meshPolygons: meshContents.polygons,
            planeOrigin: commonArguments.planeOrigin,
            firstPlaneVector: commonArguments.firstPlaneVector,
            secondPlaneVector: commonArguments.secondPlaneVector,
            planeNormal: commonArguments.planeNormal,
            damagePolygonsOnPlane: [
                rectangle(minX: 0, minY: 0, maxX: 0.0675, maxY: 0.27)
            ],
            damageConfidenceScores: [1],
            heightFromGround: 1,
            predictionModel: predictionModel
        )
        let aboveThreshold = try processor.analyzeMeshWindows(
            meshPolygons: meshContents.polygons,
            planeOrigin: commonArguments.planeOrigin,
            firstPlaneVector: commonArguments.firstPlaneVector,
            secondPlaneVector: commonArguments.secondPlaneVector,
            planeNormal: commonArguments.planeNormal,
            damagePolygonsOnPlane: [
                rectangle(minX: 0, minY: 0, maxX: 0.0676, maxY: 0.27)
            ],
            damageConfidenceScores: [1],
            heightFromGround: 1,
            predictionModel: predictionModel
        )

        XCTAssertEqual(atThreshold.windows[0].damageOverlapRatio, 0.25, accuracy: 0.000_001)
        XCTAssertEqual(atThreshold.windows[0].surfaceDisruptionLogit, 0, accuracy: 0.000_001)
        XCTAssertEqual(atThreshold.windows[0].surfaceDisruptionProbability, 0.5, accuracy: 0.000_001)
        XCTAssertFalse(atThreshold.windows[0].hasSurfaceDisruption)
        XCTAssertTrue(aboveThreshold.windows[0].hasSurfaceDisruption)
    }

    func testUnavailableGPUFeatureResultFailsClosedWithoutPrediction() {
        let features = SurfaceIntegrityProcessor.makeUnavailableWindowFeatures(
            heightFromGround: 1.4,
            configuration: .pythonModelDefault
        )
        let prediction = SurfaceIntegrityProcessor.unavailableSurfaceIntegrityPrediction

        XCTAssertTrue(features.orderedValues.dropLast().allSatisfy { $0 == 0 })
        XCTAssertEqual(features[.heightFromGround], 1.4, accuracy: 0.000_001)
        XCTAssertEqual(prediction.probability, 0)
        XCTAssertFalse(prediction.isDisrupted)
        XCTAssertTrue(prediction.logit.isNaN)
    }

    func testLogisticRegressionAppliesStandardizationAndReturnsProbability() throws {
        let model = SurfaceIntegrityLogisticRegression(
            identifier: "test",
            schemaVersion: 1,
            terms: [
                .init(
                    feature: .damageOverlapRatio,
                    coefficient: 2,
                    mean: 0.2,
                    scale: 0.1,
                    missingValue: 0
                ),
                .init(
                    feature: .maximumDamageConfidence,
                    coefficient: -1,
                    mean: 0.5,
                    scale: 0.25,
                    missingValue: 0
                )
            ],
            intercept: 0.3,
            classificationThreshold: 0.5
        )

        let prediction = try model.predict(features: [
            .damageOverlapRatio: 0.4,
            .maximumDamageConfidence: 0.75
        ])

        XCTAssertEqual(prediction.logit, 3.3, accuracy: 0.000_001)
        XCTAssertEqual(prediction.probability, 1 / (1 + exp(-3.3)), accuracy: 0.000_001)
        XCTAssertTrue(prediction.isDisrupted)
    }

    func testLogisticRegressionUsesConfiguredMissingValue() throws {
        let meshFeature = SurfaceIntegrityModelFeature.windowFeature(
            SurfaceIntegrityWindowFeature("normal_deviation_mean")
        )
        let model = SurfaceIntegrityLogisticRegression(
            identifier: "missing-value-test",
            schemaVersion: 1,
            terms: [
                .init(
                    feature: meshFeature,
                    coefficient: 2,
                    mean: 1,
                    scale: 2,
                    missingValue: 3
                )
            ],
            intercept: 0,
            classificationThreshold: 0.5
        )

        let prediction = try model.predict(features: [:])

        XCTAssertEqual(prediction.logit, 2, accuracy: 0.000_001)
    }

    func testPlaceholderLogisticRegression2MatchesExportedSchema() throws {
        let model = SurfaceIntegrityAnalysisModelZoo.placeholderLogisticRegression2

        try model.validate()
        XCTAssertEqual(model.identifier, "surface-integrity-placeholder-v2")
        XCTAssertEqual(model.schemaVersion, 2)
        XCTAssertEqual(model.intercept, -2.0442088686876745, accuracy: 1e-15)
        XCTAssertEqual(model.classificationThreshold, 0.5)
        XCTAssertEqual(model.terms.count, 37)
        XCTAssertEqual(model.terms.first?.feature, .windowFeature(
            SurfaceIntegrityWindowFeature("normal_deviation_mean")
        ))
        XCTAssertEqual(model.terms.suffix(2).map(\.feature), [
            .damageOverlapRatio,
            .maximumDamageConfidence
        ])
        let selectedFeatures = Set(model.featureSchema)
        XCTAssertFalse(selectedFeatures.contains(.windowFeature(.numberOfPolygons)))
        XCTAssertFalse(selectedFeatures.contains(.windowFeature(.totalSidewalkArea)))
        XCTAssertFalse(selectedFeatures.contains(.windowFeature(.averagePolygonArea)))
        XCTAssertFalse(selectedFeatures.contains(.windowFeature(.polygonDensity)))
        XCTAssertFalse(selectedFeatures.contains(.windowFeature(.heightFromGround)))
    }

    func testPlaceholderSurfaceIntegrityModelDeclaresCompleteSchema() throws {
        let model = SurfaceIntegrityAnalysisModelZoo.placeholderLogisticRegression
        let expectedFeatureCount =
            SurfaceIntegrityFeatureConfiguration.pythonModelDefault.allColumns.count + 2
        let declaredWindowFeatures = model.terms.compactMap { term -> SurfaceIntegrityWindowFeature? in
            guard case .windowFeature(let feature) = term.feature else {
                return nil
            }
            return feature
        }

        try model.validate()
        XCTAssertEqual(model.terms.count, expectedFeatureCount)
        XCTAssertEqual(model.classificationThreshold, 0.5)
        XCTAssertEqual(model.terms.first?.feature, .damageOverlapRatio)
        XCTAssertEqual(model.terms.dropFirst().first?.feature, .maximumDamageConfidence)
        XCTAssertEqual(
            declaredWindowFeatures,
            SurfaceIntegrityFeatureConfiguration.pythonModelDefault.allColumns
        )
        XCTAssertTrue(model.terms.allSatisfy { $0.scale > 0 && $0.missingValue != nil })
    }

    func testSurfaceDisruptionAreaAddsPredictionCenterCells() {
        let area = AttributeEstimationPipeline.surfaceDisruptionArea(
            disruptedWindowCount: 3,
            centerCellSize: 0.09
        )

        XCTAssertEqual(area, 0.0243, accuracy: 0.000_001)
    }

    func testNormalizedDepthPointUsesNativeDepthDimensions() throws {
        let depthPoint = try DepthMapProcessor.depthPoint(
            fromNormalizedPoint: CGPoint(x: 0.5, y: 0.25),
            depthWidth: 256,
            depthHeight: 192
        )

        XCTAssertEqual(depthPoint.x, 128, accuracy: 0.000_001)
        XCTAssertEqual(depthPoint.y, 48, accuracy: 0.000_001)
    }

    func testWindowFeatureParityUsesAbsoluteAndRelativeTolerance() {
        let columns = [SurfaceIntegrityWindowFeature("a"), SurfaceIntegrityWindowFeature("b")]
        let cpu = [SurfaceIntegrityWindowFeatures(values: [columns[0]: 1, columns[1]: 1_000], orderedColumns: columns)]
        let staged = [SurfaceIntegrityWindowFeatures(values: [columns[0]: 1.000_05, columns[1]: 1_000.5], orderedColumns: columns)]
        let summary = SurfaceIntegrityProcessor.compareWindowFeatures(
            cpu: cpu, staged: staged, retainedWindowIndices: [7],
            gpuSupportedColumns: Set(columns), absoluteTolerance: 1e-4, relativeTolerance: 1e-3
        )
        XCTAssertTrue(summary.hasParity)
        XCTAssertEqual(summary.totalMismatchCount, 0)
        XCTAssertEqual(summary.comparedValueCount, 2)
    }

    func testWindowFeatureParityTreatsMatchingNaNAndInfinityCorrectly() {
        let columns = [SurfaceIntegrityWindowFeature("nan"), SurfaceIntegrityWindowFeature("inf")]
        let features = SurfaceIntegrityWindowFeatures(
            values: [columns[0]: .nan, columns[1]: .infinity], orderedColumns: columns
        )
        let summary = SurfaceIntegrityProcessor.compareWindowFeatures(
            cpu: [features], staged: [features], retainedWindowIndices: [0],
            gpuSupportedColumns: Set(columns)
        )
        XCTAssertTrue(summary.hasParity)
    }

    func testWindowFeatureParitySeparatesCategoriesAndLimitsDetails() {
        let gpuColumns = (0..<6).map { SurfaceIntegrityWindowFeature("gpu_\($0)") }
        let cpuOnly = SurfaceIntegrityWindowFeature("cpu")
        let columns = gpuColumns + [cpuOnly]
        let referenceValues = Dictionary(uniqueKeysWithValues: columns.map { ($0, Float(1)) })
        let stagedValues = Dictionary(uniqueKeysWithValues: columns.map { ($0, Float(2)) })
        let reference = [SurfaceIntegrityWindowFeatures(values: referenceValues, orderedColumns: columns)]
        let staged = [SurfaceIntegrityWindowFeatures(values: stagedValues, orderedColumns: columns)]
        let summary = SurfaceIntegrityProcessor.compareWindowFeatures(
            cpu: reference, staged: staged, retainedWindowIndices: [0],
            gpuSupportedColumns: Set(gpuColumns), detailLimit: 5
        )
        XCTAssertEqual(summary.gpuSupportedMismatchCount, 6)
        XCTAssertEqual(summary.cpuOnlyMismatchCount, 1)
        XCTAssertEqual(summary.details.count, 5)
        XCTAssertTrue(summary.details.contains { !$0.isGPUSupported })
    }

    func testGPUWindowFeaturesMatchCPUAboveThreadgroupWidth() throws {
        let count = 300
        let details = (0..<count).map { index in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index) * 0.000_01, 0, 0),
                normal: SIMD3<Float>(0, 1, 0),
                area: 0.001 + Float(index % 5) * 0.000_1,
                angularDeviationDegrees: Float(index % 31)
            )
        }
        let residuals = (0..<count).map { Float($0 % 17) * 0.001 - 0.008 }
        let tilts = (0..<count).map {
            SignedTiltData(
                tiltUDegrees: Float($0 % 13),
                tiltVDegrees: -Float($0 % 11),
                tiltMagnitudeDegrees: Float($0 % 7)
            )
        }
        let processor = try SurfaceIntegrityProcessor()
        let gpuMembership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: count),
            gridOriginU: 0,
            gridOriginV: 0,
            gridShape: SIMD2<Int32>(1, 1)
        )
        let cpuMembership = try processor.materializeSlidingWindowMembershipForCPU(gpuMembership)
            .membershipCSR
        let intermediate = try processor.computeGPUWindowFeatureIntermediate(
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            membership: gpuMembership
        )
        XCTAssertEqual(intermediate.reductions[0].count, UInt32(count))
        XCTAssertEqual(intermediate.reductions[0].minimum, 0, accuracy: 0.000_001)
        XCTAssertEqual(intermediate.reductions[0].maximum, 30, accuracy: 0.000_001)
        let staged = try processor.processStagedWindowFeatures(
            intermediate: intermediate,
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            membershipCSR: cpuMembership,
            retainedWindowIndices: [0],
            heightFromGround: 1.2
        )
        let cpu = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            heightFromGround: 1.2
        )
        let summary = SurfaceIntegrityProcessor.compareWindowFeatures(
            cpu: [cpu], staged: staged.features, retainedWindowIndices: [0],
            gpuSupportedColumns: staged.supportedColumns
        )
        let mismatchDescription = summary.details.map {
            "\($0.feature.rawValue): cpu=\($0.cpuValue) gpu=\($0.stagedValue) "
                + "abs=\($0.absoluteError) rel=\($0.relativeError)"
        }
        XCTAssertTrue(summary.hasParity, "Mismatches: \(mismatchDescription)")
    }

    func testGPUWindowCenteredMomentsMatchCPUForNonzeroLowVarianceValues() throws {
        let count = 96
        let details = (0..<count).map { index in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index) * 0.000_01, 0, 0),
                normal: SIMD3<Float>(0, 1, 0),
                area: 0.001,
                angularDeviationDegrees: 45 + Float(index % 5) * 0.01
            )
        }
        let residuals = (0..<count).map { 1.25 + Float($0 % 7) * 0.000_1 }
        let tilts = (0..<count).map {
            SignedTiltData(
                tiltUDegrees: 75 + Float($0 % 5) * 0.01,
                tiltVDegrees: -60 + Float($0 % 3) * 0.01,
                tiltMagnitudeDegrees: 15 + Float($0 % 7) * 0.01
            )
        }
        let processor = try SurfaceIntegrityProcessor()
        let gpuMembership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: count),
            gridOriginU: 0,
            gridOriginV: 0,
            gridShape: SIMD2<Int32>(1, 1)
        )
        let cpuMembership = try processor.materializeSlidingWindowMembershipForCPU(gpuMembership)
            .membershipCSR
        let intermediate = try processor.computeGPUWindowFeatureIntermediate(
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            membership: gpuMembership
        )
        let staged = try processor.processStagedWindowFeatures(
            intermediate: intermediate,
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            membershipCSR: cpuMembership,
            retainedWindowIndices: [0],
            heightFromGround: 1.2
        )
        let cpu = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: details,
            heightResiduals: residuals,
            signedTiltData: tilts,
            heightFromGround: 1.2
        )
        let summary = SurfaceIntegrityProcessor.compareWindowFeatures(
            cpu: [cpu], staged: staged.features, retainedWindowIndices: [0],
            gpuSupportedColumns: staged.supportedColumns
        )
        let mismatchDescription = summary.details.map {
            "\($0.feature.rawValue): cpu=\($0.cpuValue) gpu=\($0.stagedValue) "
                + "abs=\($0.absoluteError) rel=\($0.relativeError)"
        }
        XCTAssertTrue(summary.hasParity, "Mismatches: \(mismatchDescription)")
    }

    func testGPUOrderStatisticPlanUsesConfigurationColumnSlots() throws {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .signedTiltV,
            label: "custom",
            centralTendencyFeatures: [.mean, .median],
            percentileFeatures: [75],
            tailFeatures: [],
            distributionShapeFeatures: []
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [group])
        )

        XCTAssertEqual(plan.featureStride, 8)
        XCTAssertEqual(plan.primaryDescriptors.count, 2)
        XCTAssertEqual(plan.primaryDescriptors[0].destinationFeatureSlot, 1)
        XCTAssertEqual(plan.primaryDescriptors[1].destinationFeatureSlot, 2)
        XCTAssertEqual(plan.primaryDescriptors.map(\.percentile), [50, 75])
    }

    func testGPUOrderStatisticPlanCompilesMedianAsPercentile50() throws {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .normalDeviation,
            centralTendencyFeatures: [.median], percentileFeatures: [],
            tailFeatures: [], distributionShapeFeatures: []
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [group])
        )

        XCTAssertEqual(plan.primaryDescriptors.count, 1)
        XCTAssertEqual(plan.primaryDescriptors[0].operation, SurfaceIntegrityOrderStatisticOperation.percentile.rawValue)
        XCTAssertEqual(plan.primaryDescriptors[0].percentile, 50)
    }

    func testGPUOrderStatisticPlanReusesConfiguredMedianForMAD() throws {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .normalDeviation,
            centralTendencyFeatures: [.median, .medianAbsoluteDeviation],
            percentileFeatures: [], tailFeatures: [], distributionShapeFeatures: []
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [group])
        )

        XCTAssertEqual(plan.primaryDescriptors.count, 1)
        XCTAssertEqual(plan.madDescriptors.count, 1)
        XCTAssertEqual(plan.madDescriptors[0].dependencySlot, 0)
        XCTAssertEqual(plan.madDescriptors[0].destinationFeatureSlot, 1)
    }

    func testGPUOrderStatisticPlanCreatesInternalMedianForMADWhenNeeded() throws {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .heightResidual,
            centralTendencyFeatures: [.medianAbsoluteDeviation],
            percentileFeatures: [], tailFeatures: [], distributionShapeFeatures: []
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [group])
        )

        XCTAssertEqual(plan.primaryDescriptors.count, 1)
        XCTAssertEqual(plan.primaryDescriptors[0].destinationFeatureSlot, UInt32.max)
        XCTAssertEqual(plan.madDescriptors[0].dependencySlot, 0)
        XCTAssertEqual(plan.madDescriptors[0].destinationFeatureSlot, 0)
    }

    func testGPUOrderStatisticSharedTypesHaveExpectedLayout() {
        XCTAssertEqual(MemoryLayout<SurfaceIntegrityOrderStatisticDescriptorGPU>.stride, 20)
        XCTAssertEqual(MemoryLayout<SurfaceIntegrityOrderStatisticDescriptorGPU>.alignment, 4)
    }

    func testGPUOrderStatisticPlanRejectsInvalidPercentilesAndSlots() {
        let group = SurfaceIntegrityFeatureGroupConfiguration(
            source: .signedTiltU,
            centralTendencyFeatures: [], percentileFeatures: [-1, 101],
            tailFeatures: [], distributionShapeFeatures: []
        )

        XCTAssertThrowsError(try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [group])
        ))
    }

    func testWeightedPercentileBreaksEqualValueTiesByPolygonIndex() {
        let result = SurfaceIntegrityProcessor.weightedPercentile(
            values: [0, 10, 10],
            weights: [1, 100, 1],
            polygonIndices: [0, 2, 1],
            percentile: 2
        )

        XCTAssertEqual(result, 10, accuracy: 0.000_001)
    }

    func testGPUWeightedSelectionMatchesPercentilesZero50_75_90And100() throws {
        let values: [Float] = [-10, 0, 10, 20]
        let details = values.enumerated().map { index, value in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index), 0, 0), normal: SIMD3<Float>(0, 1, 0),
                area: 1, angularDeviationDegrees: value
            )
        }
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [
            .init(
                source: .normalDeviation,
                centralTendencyFeatures: [.median],
                percentileFeatures: [0, 75, 90, 100],
                tailFeatures: [], distributionShapeFeatures: []
            )
        ])
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: values.count),
            gridOriginU: 0, gridOriginV: 0, gridShape: SIMD2<Int32>(1, 1)
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: configuration
        )

        let result = try processor.computeGPUWeightedSelections(
            surfaceDetails: details,
            heightResiduals: Array(repeating: 0, count: values.count),
            signedTiltData: Array(
                repeating: SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 0),
                count: values.count
            ),
            membership: membership,
            plan: plan
        )

        XCTAssertEqual(result.primaryValues.count, 5)
        XCTAssertEqual(result.primaryValues[0], 0, accuracy: 0.000_001)
        XCTAssertEqual(result.primaryValues[1], -10, accuracy: 0.000_001)
        XCTAssertEqual(result.primaryValues[2], 10, accuracy: 0.000_001)
        XCTAssertEqual(result.primaryValues[3], 16, accuracy: 0.000_001)
        XCTAssertEqual(result.primaryValues[4], 20, accuracy: 0.000_001)
    }

    func testGPUWeightedSelectionMatchesDuplicateValuesWithUnequalWeights() throws {
        let result = try gpuNormalDeviationSelections(
            values: [0, 10, 10], weights: [1, 100, 1], percentiles: [2]
        )
        let expected = SurfaceIntegrityProcessor.weightedPercentile(
            values: [0, 10, 10], weights: [1, 100, 1],
            polygonIndices: [0, 1, 2], percentile: 2
        )
        XCTAssertEqual(result[0], expected, accuracy: 0.000_1)
    }

    func testGPUWeightedSelectionMatchesZeroAndVerySmallPositiveWeights() throws {
        let result = try gpuNormalDeviationSelections(
            values: [-5, 1, 9], weights: [0, 0.000_001, 1], percentiles: [0, 50, 100]
        )
        XCTAssertEqual(result[0], -5, accuracy: 0.000_001)
        XCTAssertEqual(result[1], 5, accuracy: 0.000_1)
        XCTAssertEqual(result[2], 9, accuracy: 0.000_001)
    }

    func testGPUWeightedSelectionHandlesMoreThan256Memberships() throws {
        let values = (0..<300).map { Float($0 - 150) }
        let result = try gpuNormalDeviationSelections(
            values: values, weights: Array(repeating: 1, count: values.count),
            percentiles: [50, 90]
        )
        XCTAssertEqual(result[0], -1, accuracy: 0.000_1)
        XCTAssertEqual(result[1], 119, accuracy: 0.000_1)
    }

    func testGPUWeightedSelectionHandlesEmptySingleAndConstantWindows() throws {
        let empty = try gpuNormalDeviationSelections(
            values: [7], weights: [1], percentiles: [50],
            uvCoordinates: [SIMD2<Float>(10, 10)]
        )
        XCTAssertTrue(empty[0].isNaN)
        let single = try gpuNormalDeviationSelections(values: [7], weights: [2], percentiles: [50])
        XCTAssertEqual(single[0], 7, accuracy: 0.000_001)
        let constant = try gpuNormalDeviationSelections(
            values: [4, 4, 4], weights: [1, 2, 3], percentiles: [25, 90]
        )
        XCTAssertEqual(constant, [4, 4])
    }

    func testGPUWeightedSelectionRejectsNegativeWeights() throws {
        XCTAssertThrowsError(try gpuNormalDeviationSelections(
            values: [0, 1], weights: [1, -1], percentiles: [50]
        ))
    }

    func testGPUWeightedSelectionRejectsNonFiniteValuesAndWeights() throws {
        XCTAssertThrowsError(try gpuNormalDeviationSelections(
            values: [0, .infinity], weights: [1, 1], percentiles: [50]
        ))
        XCTAssertThrowsError(try gpuNormalDeviationSelections(
            values: [0, 1], weights: [1, .nan], percentiles: [50]
        ))
    }

    func testGPUMADMatchesCPUWithConfiguredMedianReuse() throws {
        let details = [Float(1), 2, 100].enumerated().map { index, value in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index), 0, 0), normal: SIMD3<Float>(0, 1, 0),
                area: 1, angularDeviationDegrees: value
            )
        }
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [
            .init(
                source: .normalDeviation,
                centralTendencyFeatures: [.median, .medianAbsoluteDeviation],
                percentileFeatures: [], tailFeatures: [], distributionShapeFeatures: []
            )
        ])
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: 3),
            gridOriginU: 0, gridOriginV: 0, gridShape: SIMD2<Int32>(1, 1)
        )
        let result = try processor.computeGPUWeightedSelections(
            surfaceDetails: details, heightResiduals: [0, 0, 0],
            signedTiltData: Array(
                repeating: SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 0),
                count: 3
            ),
            membership: membership,
            plan: SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(configuration: configuration)
        )

        XCTAssertEqual(result.primaryValues, [1.5])
        XCTAssertEqual(result.madValues[0], 0.5, accuracy: 0.000_1)
    }

    func testGPUMADMatchesCPUWithInternalMedianDependency() throws {
        let values = (0..<300).map { Float($0 % 11) }
        let details = values.enumerated().map { index, value in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index), 0, 0), normal: SIMD3<Float>(0, 1, 0),
                area: Float(index % 3 + 1), angularDeviationDegrees: value
            )
        }
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [
            .init(
                source: .normalDeviation,
                centralTendencyFeatures: [.medianAbsoluteDeviation],
                percentileFeatures: [], tailFeatures: [], distributionShapeFeatures: []
            )
        ])
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: values.count),
            gridOriginU: 0, gridOriginV: 0, gridShape: SIMD2<Int32>(1, 1)
        )
        let result = try processor.computeGPUWeightedSelections(
            surfaceDetails: details, heightResiduals: Array(repeating: 0, count: values.count),
            signedTiltData: Array(
                repeating: SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 0),
                count: values.count
            ), membership: membership,
            plan: SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(configuration: configuration)
        )
        let expected = SurfaceIntegrityProcessor.weightedMedianAbsoluteDeviation(
            values: values, weights: details.map(\.area), polygonIndices: Array(values.indices)
        )
        XCTAssertEqual(result.madValues[0], expected, accuracy: 0.000_1)
    }

    func testGPUMADRejectsInvalidDependencySlot() throws {
        let invalidMAD = SurfaceIntegrityOrderStatisticDescriptorGPU(
            source: 0,
            operation: SurfaceIntegrityOrderStatisticOperation.medianAbsoluteDeviation.rawValue,
            percentile: 50,
            dependencySlot: 99,
            destinationFeatureSlot: 0
        )
        let base = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: .init(featureGroups: [
                .init(
                    source: .normalDeviation, centralTendencyFeatures: [.median],
                    percentileFeatures: [], tailFeatures: [], distributionShapeFeatures: []
                )
            ])
        )
        let plan = SurfaceIntegrityGPUOrderStatisticPlan(
            primaryDescriptors: base.primaryDescriptors,
            madDescriptors: [invalidMAD], featureStride: 6
        )
        let details = [MeshSurfaceDetail(
            centroid: .zero, normal: SIMD3<Float>(0, 1, 0), area: 1,
            angularDeviationDegrees: 1
        )]
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: [.zero], gridOriginU: 0, gridOriginV: 0,
            gridShape: SIMD2<Int32>(1, 1)
        )
        XCTAssertThrowsError(try processor.computeGPUWeightedSelections(
            surfaceDetails: details, heightResiduals: [0],
            signedTiltData: [SignedTiltData(
                tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 0
            )], membership: membership, plan: plan
        ))
    }

    func testGPUFeatureMatrixMatchesCPUDefaultConfiguration() throws {
        let values: [Float] = [1, 2, 4, 8]
        let details = values.enumerated().map { index, value in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index), 0, 0), normal: SIMD3<Float>(0, 1, 0),
                area: Float(index + 1) * 0.001, angularDeviationDegrees: value
            )
        }
        let residuals: [Float] = [-0.02, -0.01, 0.01, 0.03]
        let tilts = values.map {
            SignedTiltData(tiltUDegrees: $0, tiltVDegrees: -$0, tiltMagnitudeDegrees: $0 * 0.5)
        }
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: Array(repeating: .zero, count: values.count),
            gridOriginU: 0, gridOriginV: 0, gridShape: SIMD2<Int32>(1, 1)
        )
        let result = try processor.computeCompleteGPUWindowFeatures(
            surfaceDetails: details, heightResiduals: residuals, signedTiltData: tilts,
            membership: membership, retainedWindowIndices: [0], heightFromGround: 1.2
        )
        let cpu = try SurfaceIntegrityProcessor.processWindowFeatures(
            surfaceDetails: details, heightResiduals: residuals, signedTiltData: tilts,
            heightFromGround: 1.2, polygonIndices: Array(values.indices)
        )

        XCTAssertEqual(result.featureStride, cpu.orderedValues.count)
        for (gpu, expected) in zip(result.values, cpu.orderedValues) {
            XCTAssertEqual(gpu, expected, accuracy: max(0.000_1, abs(expected) * 0.001))
        }
    }

    func testGPUFeatureMatrixPreservesEmptyWindowPlaceholders() throws {
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [
            .init(
                source: .normalDeviation,
                centralTendencyFeatures: [.median, .medianAbsoluteDeviation],
                percentileFeatures: [75],
                tailFeatures: [],
                distributionShapeFeatures: []
            )
        ])
        let details = [MeshSurfaceDetail(
            centroid: .zero,
            normal: SIMD3<Float>(0, 1, 0),
            area: 0.01,
            angularDeviationDegrees: 4
        )]
        let tilts = [SignedTiltData(
            tiltUDegrees: 0,
            tiltVDegrees: 0,
            tiltMagnitudeDegrees: 0
        )]
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: [.zero],
            gridOriginU: 0,
            gridOriginV: 0,
            gridShape: SIMD2<Int32>(2, 1)
        )
        let plan = try SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(
            configuration: configuration
        )
        let selection = try processor.computeGPUWeightedSelections(
            surfaceDetails: details,
            heightResiduals: [0],
            signedTiltData: tilts,
            membership: membership,
            plan: plan
        )
        XCTAssertTrue(selection.primaryValues[plan.primaryDescriptors.count].isNaN)
        XCTAssertTrue(selection.madValues[plan.madDescriptors.count].isNaN)

        let result = try processor.computeCompleteGPUWindowFeatures(
            surfaceDetails: details,
            heightResiduals: [0],
            signedTiltData: tilts,
            membership: membership,
            retainedWindowIndices: [0, 1],
            heightFromGround: 1.2,
            configuration: configuration
        )
        let emptyRow = Array(result.values[result.featureStride..<(result.featureStride * 2)])
        let heightIndex = configuration.allColumns.firstIndex(of: .heightFromGround)
        for index in emptyRow.indices where index != heightIndex {
            XCTAssertEqual(emptyRow[index], 0)
        }
        XCTAssertEqual(emptyRow[heightIndex!], 1.2, accuracy: 0.000_001)
    }

    private func featureClass(geometry: MappingGeometry) throws -> AccessibilityFeatureClass {
        guard let featureClass = AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first(where: {
            $0.kind.oswPolicy.oswElementClass.geometry == geometry
        }) else {
            throw XCTSkip("No configured accessibility feature class uses \(geometry) geometry.")
        }
        return featureClass
    }

    private func rgbaPixels(
        from image: CGImage
    ) -> (_ x: Int, _ y: Int) -> (red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
        CIContext().render(
            CIImage(cgImage: image),
            toBitmap: &bytes,
            rowBytes: bytesPerRow,
            bounds: CGRect(x: 0, y: 0, width: width, height: height),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        return { x, y in
            let offset = y * bytesPerRow + x * 4
            return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
        }
    }

    private func featureClass(isUniquePerCapture: Bool) throws -> AccessibilityFeatureClass {
        guard let featureClass = AccessibilityFeatureConfig.mapillaryCustom12Config.classes.first(where: {
            $0.kind.isUniquePerCapture == isUniquePerCapture
        }) else {
            throw XCTSkip("No configured accessibility feature class has isUniquePerCapture=\(isUniquePerCapture).")
        }
        return featureClass
    }

    private func makeEditableFeature(
        featureClass: AccessibilityFeatureClass
    ) -> EditableAccessibilityFeature {
        EditableAccessibilityFeature(
            accessibilityFeatureClass: featureClass,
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

    private func makeEditableFeature(
        attributeValues: [AccessibilityFeatureAttribute: AccessibilityFeatureAttribute.Value?] = [:]
    ) throws -> EditableAccessibilityFeature {
        EditableAccessibilityFeature(
            accessibilityFeatureClass: try featureClass(geometry: .linestring),
            contourDetails: ContourDetails(
                centroid: .zero,
                boundingBox: .zero,
                normalizedPoints: [],
                area: 0,
                perimeter: 0
            ),
            locationDetails: nil,
            calculatedAttributeValues: [:],
            attributeValues: attributeValues,
            experimentalAttributeValues: [:]
        )
    }

    private func makeMappedFeature(
        featureClass: AccessibilityFeatureClass,
        locationDetails: LocationDetails? = nil,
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
            locationDetails: locationDetails,
            isExisting: isExisting,
            oswElement: oswElement,
            calculatedAttributeValues: [:],
            attributeValues: [:],
            experimentalAttributeValues: [:]
        )
    }

    private func makePoint(
        id: String,
        coordinate: CLLocationCoordinate2D,
        featureClass: AccessibilityFeatureClass,
        captureId: UUID? = nil
    ) -> OSWPoint {
        var additionalTags: [String: String] = [:]
        additionalTags[APIConstants.TagKeys.captureIdKey] = captureId?.uuidString
        return OSWPoint(
            id: id,
            version: "1",
            oswElementClass: featureClass.kind.oswPolicy.oswElementClass,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            attributeValues: [:],
            experimentalAttributeValues: [:],
            additionalTags: additionalTags
        )
    }

    private func makeLine(
        id: String,
        pointRefs: [String],
        featureClass: AccessibilityFeatureClass
    ) -> OSWLineString {
        OSWLineString(
            id: id,
            version: "1",
            oswElementClass: featureClass.kind.oswPolicy.oswElementClass,
            attributeValues: [:],
            experimentalAttributeValues: [:],
            pointRefs: pointRefs
        )
    }

    private func makePolygon(
        id: String,
        pointRefs: [String],
        featureClass: AccessibilityFeatureClass
    ) -> OSWPolygon {
        OSWPolygon(
            id: id,
            version: "1",
            oswElementClass: featureClass.kind.oswPolicy.oswElementClass,
            attributeValues: [:],
            experimentalAttributeValues: [:],
            pointRefs: pointRefs
        )
    }

    private func pointLocation(latitude: CLLocationDegrees, longitude: CLLocationDegrees) -> LocationDetails {
        LocationDetails(locations: [
            LocationElement(
                coordinates: [CLLocationCoordinate2D(latitude: latitude, longitude: longitude)],
                isWay: false,
                isClosed: false
            )
        ])
    }

    private func wayLocation(
        _ coordinates: [CLLocationCoordinate2D],
        isClosed: Bool
    ) -> LocationDetails {
        LocationDetails(locations: [
            LocationElement(coordinates: coordinates, isWay: true, isClosed: isClosed)
        ])
    }

    private func offset(
        _ coordinate: CLLocationCoordinate2D,
        northMeters: CLLocationDistance
    ) -> CLLocationCoordinate2D {
        let mapPoint = MKMapPoint(coordinate)
        return MKMapPoint(
            x: mapPoint.x,
            y: mapPoint.y - northMeters * MKMapPointsPerMeterAtLatitude(coordinate.latitude)
        ).coordinate
    }

    private func rectangle(minX: Float, minY: Float, maxX: Float, maxY: Float) -> [SIMD2<Float>] {
        [
            SIMD2<Float>(minX, minY), SIMD2<Float>(maxX, minY),
            SIMD2<Float>(maxX, maxY), SIMD2<Float>(minX, maxY)
        ]
    }

    private func gpuNormalDeviationSelections(
        values: [Float], weights: [Float], percentiles: [Int],
        uvCoordinates: [SIMD2<Float>]? = nil
    ) throws -> [Float] {
        let details = values.enumerated().map { index, value in
            MeshSurfaceDetail(
                centroid: SIMD3<Float>(Float(index), 0, 0), normal: SIMD3<Float>(0, 1, 0),
                area: weights[index], angularDeviationDegrees: value
            )
        }
        let configuration = SurfaceIntegrityFeatureConfiguration(featureGroups: [
            .init(
                source: .normalDeviation, centralTendencyFeatures: [],
                percentileFeatures: percentiles, tailFeatures: [], distributionShapeFeatures: []
            )
        ])
        let processor = try SurfaceIntegrityProcessor()
        let membership = try processor.computeSlidingWindowMembershipGPU(
            uvCoordinates: uvCoordinates ?? Array(repeating: .zero, count: values.count),
            gridOriginU: 0, gridOriginV: 0, gridShape: SIMD2<Int32>(1, 1)
        )
        return try processor.computeGPUWeightedSelections(
            surfaceDetails: details,
            heightResiduals: Array(repeating: 0, count: values.count),
            signedTiltData: Array(
                repeating: SignedTiltData(tiltUDegrees: 0, tiltVDegrees: 0, tiltMagnitudeDegrees: 0),
                count: values.count
            ),
            membership: membership,
            plan: SurfaceIntegrityProcessor.makeGPUOrderStatisticPlan(configuration: configuration)
        ).primaryValues
    }


}
