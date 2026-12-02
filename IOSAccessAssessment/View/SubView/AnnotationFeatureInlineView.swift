//
//  AnnotationFeatureInlineView.swift
//  IOSAccessAssessment
//

import CoreLocation
import PointNMapShared
import SwiftUI

func annotationFeatureInlineSelectedElementID(
    for accessibilityFeature: MappedEditableAccessibilityFeature
) -> String? {
    guard accessibilityFeature.isExisting else {
        return nil
    }
    return accessibilityFeature.oswElement?.id
}

struct AnnotationFeatureInlineView: View {
    let accessibilityFeature: MappedEditableAccessibilityFeature
    let measurementUnitPreferences: MeasurementUnitPreferences

    @State private var selectedElementId: String?
    @State private var mapPresentation: AnnotationFeatureInlineMapPresentation?
    @State private var errorMessage: String?

    init(
        accessibilityFeature: MappedEditableAccessibilityFeature,
        measurementUnitPreferences: MeasurementUnitPreferences
    ) {
        self.accessibilityFeature = accessibilityFeature
        self.measurementUnitPreferences = measurementUnitPreferences
        _selectedElementId = State(
            initialValue: annotationFeatureInlineSelectedElementID(
                for: accessibilityFeature
            )
        )
    }

    var body: some View {
        AnnotationFeatureInlineViewBase(
            accessibilityFeature: accessibilityFeature,
            measurementUnitPreferences: measurementUnitPreferences
        ) { feature in
            AnnotationFeatureInlineLocationSection(
                accessibilityFeature: feature,
                selectedElementId: $selectedElementId,
                onPresentMap: presentMap
            )
        }
        .fullScreenCover(item: $mapPresentation) { presentation in
            OSWElementMapSelectionView(
                candidates: presentation.candidates,
                capturedFeatureLocation: presentation.capturedFeatureLocation,
                initialSelection: presentation.initialSelection,
                onConfirm: applySelection
            )
        }
        .alert(
            AnnotationMappedFeatureDetailViewConstants.Texts.selectionUnavailableTitle,
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        errorMessage = nil
                    }
                }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Please select another element.")
        }
        .onChange(of: accessibilityFeature.id) { _, _ in
            resetState()
        }
    }

    private var currentSelection: OSWElementSelection {
        selectedElementId.map(OSWElementSelection.existingElement(id:))
            ?? .newElement
    }

    private func presentMap() {
        guard let locationDetails = accessibilityFeature.locationDetails else {
            errorMessage = "No coordinates are available for this feature."
            return
        }

        mapPresentation = AnnotationFeatureInlineMapPresentation(
            candidates: accessibilityFeature.relevantOSWElements,
            capturedFeatureLocation: locationDetails,
            initialSelection: currentSelection
        )
    }

    private func applySelection(_ selection: OSWElementSelection) throws {
        do {
            try accessibilityFeature.applyOSWElementSelection(selection)

            switch selection {
            case .newElement:
                selectedElementId = nil
            case .existingElement(let id):
                selectedElementId = id
            }
        } catch {
            errorMessage = error.localizedDescription
            throw error
        }
    }

    private func resetState() {
        selectedElementId = annotationFeatureInlineSelectedElementID(
            for: accessibilityFeature
        )
        mapPresentation = nil
        errorMessage = nil
    }
}

private struct AnnotationFeatureInlineMapPresentation: Identifiable {
    let id = UUID()
    let candidates: [OSWElementCandidate]
    let capturedFeatureLocation: LocationDetails
    let initialSelection: OSWElementSelection
}

private struct AnnotationFeatureInlineLocationSection: View {
    let accessibilityFeature: MappedEditableAccessibilityFeature
    @Binding var selectedElementId: String?
    let onPresentMap: () -> Void

    private let locationFormatter = AnnotationFeatureDetailLocationFormatter()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                rowLabel(AnnotationViewConstants.Texts.featureDetailViewLocationKey)

                if let featureLocation = accessibilityFeature.getLastLocationCoordinate() {
                    Text(formatted(featureLocation.latitude))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(formatted(featureLocation.longitude))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(AnnotationMappedFeatureDetailViewConstants.Texts.invalidTextKey)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .combine)

            HStack(alignment: .center, spacing: 8) {
                rowLabel("TDEI Element")

                if let selectedElementId {
                    Text("ID: \(selectedElementId)")
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("Add New")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button(action: onPresentMap) {
                    Image(systemName: "map")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .disabled(!canPresentMap)
                .accessibilityLabel(
                    AnnotationMappedFeatureDetailViewConstants.Texts.selectOnMapTitle
                )
                .accessibilityHint(
                    "Shows nearby compatible network elements and the captured feature."
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.background)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
        }
    }

    private var canPresentMap: Bool {
        accessibilityFeature.locationDetails != nil
    }

    private func rowLabel(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func formatted(_ value: CLLocationDegrees) -> String {
        locationFormatter.string(from: NSNumber(value: value))
            ?? AnnotationMappedFeatureDetailViewConstants.Texts.invalidTextKey
    }
}
