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
                onSelect: applySelection,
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
    let onSelect: (OSWElementSelection) throws -> Void
    let onPresentMap: () -> Void

    private let locationFormatter = AnnotationFeatureDetailLocationFormatter()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AnnotationViewConstants.Texts.featureDetailViewLocationKey)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            if let featureLocation = accessibilityFeature.getLastLocationCoordinate() {
                AnnotationFeatureInlineCoordinateRow(
                    latitude: formatted(featureLocation.latitude),
                    longitude: formatted(featureLocation.longitude)
                )

                if canPresentMap {
                    Button(action: onPresentMap) {
                        Label(
                            AnnotationMappedFeatureDetailViewConstants.Texts.selectOnMapTitle,
                            systemImage: "map"
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                    .frame(minHeight: 44)
                    .accessibilityHint(
                        "Shows nearby compatible network elements and the captured feature."
                    )
                }

                Text(
                    AnnotationMappedFeatureDetailViewConstants.Texts.elementToUpdateTitle
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)

                AnnotationFeatureInlineSelectionRow(
                    title: AnnotationMappedFeatureDetailViewConstants.Texts.addNewElementTitle,
                    isSelected: selectedElementId == nil
                ) {
                    select(elementId: nil)
                }

                ForEach(accessibilityFeature.relevantOSWElements) { candidate in
                    AnnotationFeatureInlineSelectionRow(
                        title: "TDEI Element ID: \(candidate.id)",
                        isSelected: selectedElementId == candidate.id
                    ) {
                        select(elementId: candidate.id)
                    }
                }
            } else {
                Text(AnnotationMappedFeatureDetailViewConstants.Texts.invalidTextKey)
                    .foregroundStyle(.secondary)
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
            && !accessibilityFeature.relevantOSWElements.isEmpty
    }

    private func select(elementId: String?) {
        let selection = elementId.map(OSWElementSelection.existingElement(id:))
            ?? .newElement
        try? onSelect(selection)
    }

    private func formatted(_ value: CLLocationDegrees) -> String {
        locationFormatter.string(from: NSNumber(value: value))
            ?? AnnotationMappedFeatureDetailViewConstants.Texts.invalidTextKey
    }
}

private struct AnnotationFeatureInlineSelectionRow: View {
    let title: String
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack {
                Text(title)
                    .foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

private struct AnnotationFeatureInlineCoordinateRow: View {
    let latitude: String
    let longitude: String

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            GridRow {
                Text("Latitude")
                    .foregroundStyle(.secondary)
                Text(latitude)
            }
            GridRow {
                Text("Longitude")
                    .foregroundStyle(.secondary)
                Text(longitude)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
