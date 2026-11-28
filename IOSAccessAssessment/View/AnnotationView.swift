//
//  AnnotationView.swift
//  IOSAccessAssessment
//
//  Created by Himanshu on 11/10/25.
//

import SwiftUI
import TipKit
import CoreLocation
import simd
import PointNMapShared

enum AnnotationViewConstants {
    enum Texts {
        static let annotationViewTitle = "Annotation"
        
        static let currentClassPrefixText = "Selected class"
        static let finishText = "Finish"
        static let nextText = "Next"
        
        static let selectObjectText = "Select an object"
        static let allText = "All"
        static let individualText = "Individual"
        static let detailsText = "Details"
        static let keepText = "Keep"
        static let discardText = "Discard"
        static let fromGroupText = "Group"
        static let individualChoiceText = "Override"
        static let useGroupDecisionText = "Use group decision"
        
        static let loadingPageText = "Loading. Please wait..."
        
        /// Feature Detail View Text
        static let featureDetailViewTitle = "Feature Details"
        static let featureDetailViewIdKey = "ID"
        static let featureDetailViewLocationKey = "Location"
        static let featureDetailNotAvailableText = "Not Available"
        
        /// Alert texts
        static let managerStatusAlertTitleKey = "Error"
        static let managerStatusAlertDismissButtonKey = "OK"
        static let managerStatusAlertMessageDismissScreenSuffixKey = "Press OK to close this screen."
        static let managerStatusAlertMessageDismissAlertSuffixKey = "Press OK to dismiss this alert."
        static let apiChangesetUploadStatusAlertTitleKey = "Upload Error"
        static let apiChangesetUploadStatusAlertDismissButtonKey = "OK"
        static let apiChangesetUploadStatusAlertGenericMessageKey = "Failed to upload features. Press OK to dismiss this alert."
        static let apiChangesetUploadStatusAlertMessageSuffixKey = " feature(s) failed to upload. Press OK to dismiss this alert."
    }
    
    enum Images {
        static let checkIcon = "checkmark"
        static let ellipsisIcon = "ellipsis"
        static let infoIcon = "info.circle"
        static let closeIcon = "xmark"
        static let errorIcon = "exclamationmark.triangle"
    }
}

enum AnnotationViewError: Error, LocalizedError {
    case classIndexOutofBounds
    case instanceIndexOutofBounds
    case invalidCaptureDataRecord
    case managerConfigurationFailed
    case authenticationError
    case workspaceConfigurationFailed
    case attributeEstimationFailed(Error)
    case uploadFailed
    case apiChangesetUploadFailed(APIChangesetUploadResults)
    
    var errorDescription: String? {
        switch self {
        case .classIndexOutofBounds:
            return "The Current Class is not in the list."
        case .instanceIndexOutofBounds:
            return "Exceeded the number of instances for the current class."
        case .invalidCaptureDataRecord:
            return "The Current Capture is invalid."
        case .managerConfigurationFailed:
            return "Annotation Configuration failed"
        case .authenticationError:
            return "Authentication error. Please log in again."
        case .workspaceConfigurationFailed:
            return "Workspace configuration failed. Please check your workspace settings."
        case .attributeEstimationFailed(let error):
            return "Some Attribute Estimation calculations failed. They may be ignored. \nError: \(error.localizedDescription)"
        case .uploadFailed:
            return "Failed to upload annotations."
        case .apiChangesetUploadFailed(let results):
            return "API Transmission failed with \(results.failedFeatureUploads) failed uploads."
        }
    }
}

class AnnotationFeatureClassSelectionViewModel: ObservableObject {
    @Published var currentIndex: Int? = nil
    @Published var currentClass: AccessibilityFeatureClass? = nil
    @Published var selectedAnnotationOption: AnnotationOption = .classOption(.default)
    
    func setCurrent(index: Int, classes: [AccessibilityFeatureClass]) throws {
        guard index < classes.count else {
            throw AnnotationViewError.classIndexOutofBounds
        }
        self.currentIndex = index
        self.currentClass = classes[index]
    }
    
    func setOption(option: AnnotationOption) {
        self.selectedAnnotationOption = option
    }
}

func featuresKeptForUpload(
    _ features: [MappedEditableAccessibilityFeature],
    for featureClass: AccessibilityFeatureClass
) -> [MappedEditableAccessibilityFeature] {
    features.filter { feature in
        feature.accessibilityFeatureClass == featureClass
            && feature.effectiveAnnotationDecision == .keep
    }
}

class AnnotationFeatureSelectionViewModel: ObservableObject {
    @Published var instances: [MappedEditableAccessibilityFeature] = []
    @Published var currentIndex: Int? = nil
    @Published var currentFeature: MappedEditableAccessibilityFeature? = nil
    @Published var reviewScope: AnnotationReviewScope = .all

    private var lastSelectedFeatureID: UUID?

    var groupDecision: AnnotationDecision {
        instances.first?.groupAnnotationDecision ?? .keep
    }

    var decisionSummary: AnnotationDecisionSummary {
        instances.reduce(
            into: AnnotationDecisionSummary(keptCount: 0, discardedCount: 0, exceptionCount: 0)
        ) { summary, feature in
            switch feature.effectiveAnnotationDecision {
            case .keep:
                summary = AnnotationDecisionSummary(
                    keptCount: summary.keptCount + 1,
                    discardedCount: summary.discardedCount,
                    exceptionCount: summary.exceptionCount + (feature.isAnnotationDecisionException ? 1 : 0)
                )
            case .discard:
                summary = AnnotationDecisionSummary(
                    keptCount: summary.keptCount,
                    discardedCount: summary.discardedCount + 1,
                    exceptionCount: summary.exceptionCount + (feature.isAnnotationDecisionException ? 1 : 0)
                )
            }
        }
    }
    
    func setInstances(_ instances: [MappedEditableAccessibilityFeature], currentClass: AccessibilityFeatureClass) throws {
        self.instances = instances
        lastSelectedFeatureID = instances.first?.id
        if (currentClass.kind.isUniquePerCapture) {
            reviewScope = .individual
            try setIndex(index: instances.isEmpty ? nil : 0)
        } else {
            reviewScope = .all
            try setIndex(index: nil)
        }
    }
    
    func setIndex(index: Int?) throws {
        guard let index = index else {
            self.currentIndex = nil
            self.currentFeature = nil
            return
        }
        guard index < instances.count else {
            throw AnnotationViewError.instanceIndexOutofBounds
        }
        self.currentIndex = index
        self.currentFeature = instances[index]
        lastSelectedFeatureID = instances[index].id
    }

    func setReviewScope(
        _ scope: AnnotationReviewScope,
        currentClass: AccessibilityFeatureClass
    ) throws {
        guard !currentClass.kind.isUniquePerCapture else {
            reviewScope = .individual
            if currentFeature == nil, !instances.isEmpty {
                try setIndex(index: 0)
            }
            return
        }

        reviewScope = scope
        switch scope {
        case .all:
            try setIndex(index: nil)
        case .individual:
            let restoredIndex = lastSelectedFeatureID.flatMap { featureID in
                instances.firstIndex(where: { $0.id == featureID })
            } ?? instances.indices.first
            try setIndex(index: restoredIndex)
        }
    }

    func setGroupDecision(_ decision: AnnotationDecision) {
        objectWillChange.send()
        instances.forEach { $0.setGroupAnnotationDecision(decision) }
    }

    func setIndividualDecision(_ decision: AnnotationDecision) {
        guard let currentFeature else { return }
        objectWillChange.send()
        currentFeature.setIndividualAnnotationDecision(decision)
    }

    func clearIndividualDecision() {
        guard let currentFeature else { return }
        objectWillChange.send()
        currentFeature.setIndividualAnnotationDecision(nil)
    }
    
    func setCurrent(index: Int?, instances: [MappedEditableAccessibilityFeature], currentClass: AccessibilityFeatureClass) throws {
        try setInstances(instances, currentClass: currentClass)
        try setIndex(index: index)
    }
    
    func setOptionOnFeature(option: AnnotationOption) {
        if let currentFeature = self.currentFeature {
            objectWillChange.send()
            currentFeature.setAnnotationOption(option)
        }
    }
}

class AnnotationViewStatusViewModel: ObservableObject {
    @Published var isFailed: Bool = false
    @Published var errorMessage: String = ""
    @Published var shouldDismiss: Bool = true
    
    func update(isFailed: Bool, errorMessage: String, shouldDismiss: Bool = true) {
        self.isFailed = isFailed
        self.errorMessage = errorMessage
        self.shouldDismiss = shouldDismiss
    }
    
    func update(isFailed: Bool, error: Error, shouldDismiss: Bool = true) {
        self.isFailed = isFailed
        let dismissKey = shouldDismiss ?
        AnnotationViewConstants.Texts.managerStatusAlertMessageDismissScreenSuffixKey :
        AnnotationViewConstants.Texts.managerStatusAlertMessageDismissAlertSuffixKey
        self.errorMessage = "\(error.localizedDescription) \(dismissKey)"
        self.shouldDismiss = shouldDismiss
    }
}

class APIChangesetUploadStatusViewModel: ObservableObject {
    @Published var isFailed: Bool = false
    @Published var errorMessage: String = ""
    
    func update(isFailed: Bool, errorMessage: String) {
        self.isFailed = isFailed
        self.errorMessage = errorMessage
    }
    
    func update(apiChangesetUploadResults: APIChangesetUploadResults) {
        let failedFeatureUploads = apiChangesetUploadResults.failedFeatureUploads
        if failedFeatureUploads == 0 {
            self.isFailed = true
            self.errorMessage = "Unknown Error Occurred."
        } else {
            self.isFailed = true
            self.errorMessage = "\(failedFeatureUploads) \(AnnotationViewConstants.Texts.apiChangesetUploadStatusAlertMessageSuffixKey)"
        }
    }
}

struct AnnotationView: View {
    let selectedClasses: [AccessibilityFeatureClass]
    let selectedAttributesByClass: [AccessibilityFeatureClass: Set<AccessibilityFeatureAttribute>]
    let captureLocation: CLLocationCoordinate2D
    let apiChangesetUploadController: APIChangesetUploadController
    
    @EnvironmentObject var userStateViewModel: UserStateViewModel
    @EnvironmentObject var workspaceViewModel: WorkspaceViewModel
    @EnvironmentObject var sharedAppData: SharedAppData
    @Environment(\.dismiss) var dismiss
    
    @StateObject var manager: AnnotationImageManager = AnnotationImageManager<MappedEditableAccessibilityFeature>()
    
    @StateObject var segmentationAnnontationPipeline: SegmentationAnnotationPipeline = SegmentationAnnotationPipeline()
    @StateObject var attributeEstimationPipeline: AttributeEstimationPipeline = AttributeEstimationPipeline()
    
    @StateObject private var managerStatusViewModel = AnnotationViewStatusViewModel()
    @StateObject private var apiChangesetUploadStatusViewModel = APIChangesetUploadStatusViewModel()
    @State private var interfaceOrientation: UIInterfaceOrientation = .portrait // To bind one-way with manager's orientation
    
    @StateObject var featureClassSelectionViewModel = AnnotationFeatureClassSelectionViewModel()
    @StateObject var featureSelectionViewModel = AnnotationFeatureSelectionViewModel()
    @StateObject private var surfaceDisruptionViewModel = SurfaceDisruptionAnnotationViewModel()
    @State private var isShowingAnnotationFeatureDetailView: Bool = false
    @State private var temporaryVisualizationFeatureID: UUID?
    @State private var temporaryVisualizationResults: AnnotationImageFeatureUpdateResults?
    @State private var isSegmentationOverlayVisible = true
    @State private var isSurfaceAnalysisOverlayVisible = true
    
    @State private var isShowingAnnotationHelp = false
    
    var body: some View {
        NavigationStack {
            Group {
//                HStack {
//                    Spacer()
//                    Text(AnnotationViewConstants.Texts.annotationViewTitle)
//                        .font(.headline)
//                        .padding()
//                    Spacer()
//                }
//                .overlay(
//                    HStack {
//                        Spacer()
//                        Button(action: {
//                            dismiss()
//                        }) {
//                            Image(systemName: AnnotationViewConstants.Images.closeIcon)
//                                .resizable()
//                                .frame(width: 20, height: 20)
//                        }
//                        .padding()
//                    }
//                )
                
                if let currentClass = featureClassSelectionViewModel.currentClass {
                    mainContent(currentClass: currentClass)
                } else {
                    loadingPageView()
                }
            }
            .navigationTitle(AnnotationViewConstants.Texts.annotationViewTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: AnnotationViewConstants.Images.closeIcon)
                    }
                    .accessibilityLabel("Close annotation")
                }
            }
        }
        .task {
            await handleOnAppear()
        }
        .onChange(of: featureClassSelectionViewModel.currentClass) { oldClass, newClass in
            handleOnClassChange()
        }
        /// We are using index to track change in instance, instead of the instance itself, because we want to use the index for naming the instance in the picker.
        /// To use the instance directly would require AccessibilityFeature to conform to Hashable, which is possible, by just using id.
        /// But while rendering the picker, we would need to create a new Array of enumerated instances, which would be less efficient.
        .onChange(of: featureSelectionViewModel.currentIndex) { oldIndex, newIndex in
            handleOnInstanceChange(oldIndex: oldIndex, newIndex: newIndex)
        }
        .onChange(of: surfaceDisruptionViewModel.reviewMode) { _, _ in
            refreshSurfaceDisruptionOverlay()
        }
        .onChange(of: surfaceDisruptionViewModel.reviewScope) { _, _ in
            refreshSurfaceDisruptionOverlay()
        }
        .onChange(of: surfaceDisruptionViewModel.currentRegionID) { _, _ in
            refreshSurfaceDisruptionOverlay()
        }
        .onChange(of: surfaceDisruptionViewModel.decisionSummary) { _, _ in
            refreshSurfaceDisruptionOverlay()
        }
        .sheet(isPresented: $isShowingAnnotationFeatureDetailView) {
            if let currentFeature = featureSelectionViewModel.currentFeature,
               let currentFeatureIndex = featureSelectionViewModel.currentIndex
            {
                AnnotationFeatureDetailView(
                    accessibilityFeature: currentFeature,
                    title: instanceDisplayName(
                        for: currentFeature.accessibilityFeatureClass,
                        index: currentFeatureIndex
                    ),
                    measurementUnitPreferences: userStateViewModel.measurementUnitPreferences
                )
                    .presentationDetents([.medium, .large])
            } else {
                Text(AnnotationViewConstants.Texts.featureDetailNotAvailableText)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $isShowingAnnotationHelp) {
            if let currentClass = featureClassSelectionViewModel.currentClass {
                AnnotationHelpView(
                    configuration: AnnotationHelpConfiguration(featureClass: currentClass)
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .alert(AnnotationViewConstants.Texts.managerStatusAlertTitleKey, isPresented: $managerStatusViewModel.isFailed, actions: {
            Button(AnnotationViewConstants.Texts.managerStatusAlertDismissButtonKey) {
                let shouldDismiss = managerStatusViewModel.shouldDismiss
                managerStatusViewModel.update(isFailed: false, errorMessage: "")
                if shouldDismiss {
                    dismiss()
                }
            }
        }, message: {
            Text(managerStatusViewModel.errorMessage)
        })
        .alert(AnnotationViewConstants.Texts.apiChangesetUploadStatusAlertTitleKey,
               isPresented: $apiChangesetUploadStatusViewModel.isFailed, actions: {
            Button(AnnotationViewConstants.Texts.managerStatusAlertDismissButtonKey) {
                apiChangesetUploadStatusViewModel.update(isFailed: false, errorMessage: "")
                do {
                    try moveToNextClass()
                } catch {
                    managerStatusViewModel.update(isFailed: true, error: error)
                }
            }
        }, message: {
            Text(apiChangesetUploadStatusViewModel.errorMessage)
        })
    }
    
    private func loadingPageView() -> some View {
        VStack {
            Spacer()
            Text(AnnotationViewConstants.Texts.loadingPageText)
            SpinnerView()
            Spacer()
        }
    }
    
    @ViewBuilder
    private func mainContent(currentClass: AccessibilityFeatureClass) -> some View {
        GeometryReader { geometry in
            let isLandscape = manager.interfaceOrientation.isLandscape
            let layout = isLandscape
                ? AnyLayout(HStackLayout(spacing: 0))
                : AnyLayout(VStackLayout(spacing: 0))

            layout {
                annotationImageView(currentClass: currentClass)
                    .frame(
                        width: isLandscape ? geometry.size.width / 2 : geometry.size.width,
                        height: isLandscape ? geometry.size.height : geometry.size.height / 2
                    )

                annotationPane(currentClass: currentClass)
                    .frame(
                        width: isLandscape ? geometry.size.width / 2 : geometry.size.width,
                        height: isLandscape ? geometry.size.height : geometry.size.height / 2
                    )
            }
        }
    }

    private func annotationImageView(currentClass: AccessibilityFeatureClass) -> some View {
        VStack(spacing: 0) {
            HostedAnnotationImageViewController<MappedEditableAccessibilityFeature>(
                annotationImageManager: manager,
                isSegmentationOverlayVisible: isSegmentationOverlayVisible,
                isSurfaceAnalysisOverlayVisible: isSurfaceAnalysisOverlayVisible
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            AnnotationOverlayLegendView(
                featureClass: currentClass,
                isSegmentationOverlayVisible: $isSegmentationOverlayVisible,
                isSurfaceAnalysisOverlayVisible: $isSurfaceAnalysisOverlayVisible
            )
        }
    }

    private func annotationPane(currentClass: AccessibilityFeatureClass) -> some View {
        VStack(spacing: 0) {
            ScrollView(.vertical) {
                annotationControls(currentClass: currentClass)
                    .padding(.horizontal)
                    .padding(.vertical, 12)
            }

            Divider()

            confirmAnnotationButton
                .frame(maxWidth: .infinity)
                .background(.background)
                .shadow(color: .black.opacity(0.08), radius: 4, y: -2)
        }
    }

    @ViewBuilder
    private func annotationControls(currentClass: AccessibilityFeatureClass) -> some View {
        if featureSelectionViewModel.instances.isEmpty {
            emptyInstancesView(currentClass: currentClass)
        } else {
            VStack(spacing: 12) {
            HStack {
                Spacer()
                Text("\(AnnotationViewConstants.Texts.currentClassPrefixText): \(currentClass.name)")
                    .font(.headline)
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 30)
            .overlay(
                HStack {
                    Spacer()
                    Button(action: {
                        isShowingAnnotationHelp = true
                    }) {
                        Image(systemName: AnnotationViewConstants.Images.infoIcon)
                            .resizable()
                            .frame(width: 20, height: 20)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Annotation help")
                    .accessibilityHint("Explains annotation controls and review choices")
                    .padding(.trailing, 10)
                }
            )

            if #available(iOS 17.0, *) {
                TipView(
                    AnnotationReviewInfoTip(
                        isUniquePerCapture: currentClass.kind.isUniquePerCapture
                    ),
                    arrowEdge: .top
                ) { action in
                    if action.id == AnnotationReviewInfoTip.viewHelpActionID {
                        isShowingAnnotationHelp = true
                    }
                }
            }

            if isSurfaceDisruptionReviewEligible(for: currentClass) {
                surfaceDisruptionModePicker
            }

            Divider()

            if surfaceDisruptionViewModel.reviewMode == .disruptions,
               isSurfaceDisruptionReviewEligible(for: currentClass) {
                SurfaceDisruptionAnnotationView(
                    model: surfaceDisruptionViewModel,
                    measurementUnitPreferences: userStateViewModel.measurementUnitPreferences
                )
            } else {
                if !currentClass.kind.isUniquePerCapture {
                    reviewScopePicker(currentClass: currentClass)
                }

                if currentClass.kind.isUniquePerCapture
                    || featureSelectionViewModel.reviewScope == .individual {
                    individualSelectionView(currentClass: currentClass)
                }

                if !currentClass.kind.isUniquePerCapture
                    && featureSelectionViewModel.reviewScope == .individual {
                    effectiveDecisionView()
                    Text("Override for this \(currentClass.name.capitalized)")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                annotationOptionsView(currentClass: currentClass)
                decisionSummaryView(currentClass: currentClass)
            }
            }
        }
    }

    private var surfaceDisruptionModePicker: some View {
        Picker(
            "Sidewalk review mode",
            selection: Binding(
                get: { surfaceDisruptionViewModel.reviewMode },
                set: surfaceDisruptionViewModel.setReviewMode
            )
        ) {
            Text("Sidewalk")
                .tag(SurfaceDisruptionReviewMode.sidewalk)
            Text("Surface Disruptions")
                .tag(SurfaceDisruptionReviewMode.disruptions)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Sidewalk review mode")
        .accessibilityHint("Switch between reviewing the sidewalk and detected surface disruptions")
    }

    private func emptyInstancesView(currentClass: AccessibilityFeatureClass) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "square.dashed")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Text("No instances of \(currentClass.name.capitalized) were present.")
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private var confirmAnnotationButton: some View {
        let isLastClass = isCurrentIndexLast()

        return Button(action: {
            confirmAnnotation()
        }) {
            HStack(spacing: 8) {
                Text(isLastClass
                     ? AnnotationViewConstants.Texts.finishText
                     : AnnotationViewConstants.Texts.nextText)
                Image(systemName: isLastClass ? "checkmark.seal.fill" : "arrow.right")
            }
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.tint, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func reviewScopePicker(currentClass: AccessibilityFeatureClass) -> some View {
        Picker(
            AnnotationViewConstants.Texts.selectObjectText,
            selection: Binding(
                get: { featureSelectionViewModel.reviewScope },
                set: { scope in
                    do {
                        try featureSelectionViewModel.setReviewScope(scope, currentClass: currentClass)
                    } catch {
                        managerStatusViewModel.update(isFailed: true, error: error, shouldDismiss: false)
                    }
                }
            )
        ) {
            Text("\(AnnotationViewConstants.Texts.allText) (\(featureSelectionViewModel.instances.count))")
                .tag(AnnotationReviewScope.all)
            Text(AnnotationViewConstants.Texts.individualText)
                .tag(AnnotationReviewScope.individual)
        }
        .pickerStyle(.segmented)
    }

    private func individualSelectionView(currentClass: AccessibilityFeatureClass) -> some View {
        HStack(spacing: 8) {
            if currentClass.kind.isUniquePerCapture {
                Text(instanceDisplayName(for: currentClass, index: 0))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
//                CustomPicker(
//                    label: AnnotationViewConstants.Texts.selectObjectText,
//                    selection: $featureSelectionViewModel.currentIndex,
//                    isContainsAll: false
//                ) {
//                    ForEach(featureSelectionViewModel.instances.indices, id: \.self) { featureIndex in
//                        Text(instanceDisplayName(for: currentClass, index: featureIndex))
//                            .tag(featureIndex as Int?)
//                    }
//                }
                Picker(
                    AnnotationViewConstants.Texts.selectObjectText,
                    selection: $featureSelectionViewModel.currentIndex
                ) {
                    ForEach(featureSelectionViewModel.instances.indices, id: \.self) { featureIndex in
                        Text(instanceDisplayName(for: currentClass, index: featureIndex))
                            .tag(featureIndex as Int?)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                isShowingAnnotationFeatureDetailView = true
            } label: {
                Label(
                    AnnotationViewConstants.Texts.detailsText,
                    systemImage: "doc.text"
                )
            }
            .buttonStyle(.bordered)
            .disabled(featureSelectionViewModel.currentFeature == nil)
        }
    }

    @ViewBuilder
    private func annotationOptionsView(currentClass: AccessibilityFeatureClass) -> some View {
        if currentClass.kind.isUniquePerCapture
            || featureSelectionViewModel.reviewScope == .individual {
            let selectedDecision = currentClass.kind.isUniquePerCapture
                ? featureSelectionViewModel.currentFeature?.effectiveAnnotationDecision
                : featureSelectionViewModel.currentFeature?.individualAnnotationDecision
            HStack(spacing: 8) {
                decisionButton(
                    title: AnnotationViewConstants.Texts.keepText,
                    systemImage: AnnotationViewConstants.Images.checkIcon,
                    decision: .keep,
                    selectedDecision: selectedDecision
                ) {
                    featureSelectionViewModel.setIndividualDecision(.keep)
                }
                decisionButton(
                    title: AnnotationViewConstants.Texts.discardText,
                    systemImage: "trash",
                    decision: .discard,
                    selectedDecision: selectedDecision
                ) {
                    featureSelectionViewModel.setIndividualDecision(.discard)
                }
            }
        } else {
            HStack(spacing: 8) {
                decisionButton(
                    title: "\(AnnotationViewConstants.Texts.keepText) All",
                    systemImage: AnnotationViewConstants.Images.checkIcon,
                    decision: .keep,
                    selectedDecision: featureSelectionViewModel.groupDecision
                ) {
                    featureSelectionViewModel.setGroupDecision(.keep)
                }
                decisionButton(
                    title: "\(AnnotationViewConstants.Texts.discardText) All",
                    systemImage: "trash",
                    decision: .discard,
                    selectedDecision: featureSelectionViewModel.groupDecision
                ) {
                    featureSelectionViewModel.setGroupDecision(.discard)
                }
            }
        }
    }

    private func decisionButton(
        title: String,
        systemImage: String,
        decision: AnnotationDecision,
        selectedDecision: AnnotationDecision?,
        action: @escaping () -> Void
    ) -> some View {
        let isSelected = selectedDecision == decision
        let decisionColor: Color = decision == .keep ? .green : .red

        return Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(decisionColor)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(decisionColor.opacity(isSelected ? 0.18 : 0.08))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(
                            decisionColor.opacity(isSelected ? 1 : 0.3),
                            lineWidth: isSelected ? 2 : 1
                        )
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func effectiveDecisionView() -> some View {
        if let currentFeature = featureSelectionViewModel.currentFeature {
            let decision = currentFeature.effectiveAnnotationDecision
            let decisionColor: Color = decision == .keep ? .green : .red
            let sourceText = currentFeature.individualAnnotationDecision == nil
                ? AnnotationViewConstants.Texts.fromGroupText
                : AnnotationViewConstants.Texts.individualChoiceText

            HStack(spacing: 12) {
                Label {
                    HStack(spacing: 4) {
                        Text(decision == .keep
                             ? AnnotationViewConstants.Texts.keepText
                             : AnnotationViewConstants.Texts.discardText)
                            .fontWeight(.semibold)
                        Text("(\(sourceText))")
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: decision == .keep
                          ? AnnotationViewConstants.Images.checkIcon
                          : "trash")
                }
                .foregroundStyle(decisionColor)

                Spacer(minLength: 0)

                Button(AnnotationViewConstants.Texts.useGroupDecisionText) {
                    featureSelectionViewModel.clearIndividualDecision()
                }
                .buttonStyle(.bordered)
                .disabled(currentFeature.individualAnnotationDecision == nil)
            }
            .font(.subheadline)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(decisionColor.opacity(0.1))
            )
        }
    }

    private func decisionSummaryView(currentClass: AccessibilityFeatureClass) -> some View {
        let summary = featureSelectionViewModel.decisionSummary
        return HStack(spacing: 8) {
            Text("\(summary.keptCount) kept")
                .foregroundStyle(.green)
            Text("·")
                .accessibilityHidden(true)
            Text("\(summary.discardedCount) discarded")
                .foregroundStyle(.red)
            if !currentClass.kind.isUniquePerCapture {
                Text("·")
                    .accessibilityHidden(true)
                Text("\(summary.exceptionCount) exceptions")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline.weight(.semibold))
    }

    private func instanceDisplayName(
        for featureClass: AccessibilityFeatureClass,
        index: Int
    ) -> String {
        "\(featureClass.name.capitalized) #\(index + 1)"
    }
    
    private func isCurrentIndexValid() -> Bool {
        guard let currentCaptureDataRecord = sharedAppData.currentCaptureDataRecord,
              let currentClassIndex = featureClassSelectionViewModel.currentIndex else {
            return false
        }
        let segmentedClasses = currentCaptureDataRecord.imageData.captureImageDataResults.segmentedClasses
        return (currentClassIndex >= 0 && currentClassIndex < segmentedClasses.count)
    }
    
    private func isCurrentIndexLast() -> Bool {
        guard let currentCaptureDataRecord = sharedAppData.currentCaptureDataRecord,
              let currentClassIndex = featureClassSelectionViewModel.currentIndex else {
            return false
        }
        let segmentedClasses = currentCaptureDataRecord.imageData.captureImageDataResults.segmentedClasses
        return currentClassIndex == segmentedClasses.count - 1
    }
    
    private func handleOnAppear() async {
        do {
            guard let currentCaptureDataRecord = sharedAppData.currentCaptureDataRecord else {
                throw AnnotationViewError.invalidCaptureDataRecord
            }
            var captureMeshData: (any CaptureMeshDataProtocol)? = nil
            if userStateViewModel.isEnhancedAnalysisEnabled {
                guard let captureMeshDataResults = currentCaptureDataRecord.meshData?.captureMeshDataResults else {
                    throw AnnotationViewError.invalidCaptureDataRecord
                }
                captureMeshData = CaptureImageAndMeshData(
                    captureImageData: CaptureImageData(currentCaptureDataRecord.imageData),
                    captureMeshDataResults: captureMeshDataResults
                )
            }
            let segmentedClasses = currentCaptureDataRecord.imageData.captureImageDataResults.segmentedClasses
            try segmentationAnnontationPipeline.configure()
            try attributeEstimationPipeline.configure(
                captureImageData: currentCaptureDataRecord.imageData,
                /// TODO: MESH PROCESSING: Enable mesh data processing
                captureMeshData: captureMeshData
            )
            try manager.configure(
                selectedClasses: selectedClasses, segmentationAnnotationPipeline: segmentationAnnontationPipeline,
                captureImageData: currentCaptureDataRecord.imageData,
                captureMeshData: captureMeshData,
                isEnhancedAnalysisEnabled: userStateViewModel.isEnhancedAnalysisEnabled
            )
            let captureDataHistory = Array(await sharedAppData.captureDataQueue.snapshot())
            manager.setupAlignedSegmentationLabelImages(captureDataHistory: captureDataHistory)
            try featureClassSelectionViewModel.setCurrent(index: 0, classes: segmentedClasses)
        } catch {
            managerStatusViewModel.update(isFailed: true, error: error)
        }
    }
    
    private func handleOnClassChange() {
        isSegmentationOverlayVisible = true
        isSurfaceAnalysisOverlayVisible = true
        surfaceDisruptionViewModel.setReviewMode(.sidewalk)
        surfaceDisruptionViewModel.setRegions([])

        do {
            guard let currentClass = featureClassSelectionViewModel.currentClass else {
                throw AnnotationViewError.invalidCaptureDataRecord
            }
            temporaryVisualizationFeatureID = nil
            temporaryVisualizationResults = nil
            let accessibilityFeatures = try manager.updateFeatureClass(accessibilityFeatureClass: currentClass)
            var lastEstimationError: Error? = nil
            for (index, accessibilityFeature) in accessibilityFeatures.enumerated() {
                do {
//                    try attributeEstimationPipeline.setPrerequisites(accessibilityFeature: accessibilityFeature)
                    try attributeEstimationPipeline.processLocationRequest(
                        deviceLocation: captureLocation,
                        accessibilityFeature: accessibilityFeature
                    )
                    attributeEstimationPipeline.processIsExistingRequest(
                        deviceLocation: captureLocation,
                        mappingData: sharedAppData.currentMappingData, accessibilityFeature: accessibilityFeature
                    )
                    try attributeEstimationPipeline.processAttributeRequest(
                        accessibilityFeature: accessibilityFeature,
                        attributes: selectedAttributesByClass[currentClass] ?? []
                    )
                    // TEMPORARY: Sidewalk captures normally contain one instance. Capture the
                    // final instance's visualization inputs before clearing prerequisite caches
                    // to avoid rerunning expensive attribute estimation on initial selection.
                    if index == accessibilityFeatures.index(before: accessibilityFeatures.endIndex),
                       currentClass.kind.attributes.contains(where: {
                           $0 == .width || $0 == .runningSlope || $0 == .crossSlope
                               || $0 == .surfaceIntegrity || $0 == .surfaceDisruptionArea
                       }) {
                        temporaryVisualizationFeatureID = accessibilityFeature.id
                        temporaryVisualizationResults = try makeVisualizationResults(
                            for: accessibilityFeature
                        )
                    }
                    attributeEstimationPipeline.clearPrerequisites()
                } catch {
                    lastEstimationError = error
                }
            }
            featureClassSelectionViewModel.setOption(option: .classOption(.default))
            try featureSelectionViewModel.setInstances(accessibilityFeatures, currentClass: currentClass)
            if currentClass.kind == .sidewalk,
               selectedAttributesByClass[currentClass, default: []].contains(.surfaceDisruptionArea),
               let analysis = temporaryVisualizationResults?.surfaceIntegrityWindowAnalysis {
                let clusteringResult = try SurfaceDisruptionRegionClusterer().cluster(
                    analysis: analysis,
                    configuration: .init(minimumWindowCount: 2)
                )
                surfaceDisruptionViewModel.setRegions(clusteringResult.regions)
            }
            if let lastEstimationError {
                throw AnnotationViewError.attributeEstimationFailed(lastEstimationError)
            }
        } catch AnnotationViewError.attributeEstimationFailed(let error) {
            managerStatusViewModel.update(
                isFailed: true, error: AnnotationViewError.attributeEstimationFailed(error), shouldDismiss: false
            )
        } catch {
            managerStatusViewModel.update(isFailed: true, error: error, shouldDismiss: false)
        }
    }
    
    private func handleOnInstanceChange(oldIndex: Int?, newIndex: Int?) {
        do {
            try featureSelectionViewModel.setIndex(index: featureSelectionViewModel.currentIndex)
        } catch {
            managerStatusViewModel.update(isFailed: true, error: error)
        }
        do {
            guard let currentClass = featureClassSelectionViewModel.currentClass else {
                throw AnnotationViewError.invalidCaptureDataRecord
            }
            var selection: AnnotationImageSelection<MappedEditableAccessibilityFeature>?
            var updateFeatureResults: AnnotationImageFeatureUpdateResults? = nil
            if let currentFeature = featureSelectionViewModel.currentFeature,
               let currentIndex = featureSelectionViewModel.currentIndex {
                selection = AnnotationImageSelection(
                    feature: currentFeature,
                    index: currentIndex
                )
                /// MARK: Temporary code for visualization. Incurs significant performance overhead.
                /// TODO: Check what happens when we use the cache-based methods instead
                if currentClass.kind.attributes.contains(where: {
                    $0 == .width || $0 == .runningSlope || $0 == .crossSlope
                        || $0 == .surfaceIntegrity || $0 == .surfaceDisruptionArea
                }) {
                    if temporaryVisualizationFeatureID == currentFeature.id,
                       let temporaryVisualizationResults {
                        updateFeatureResults = temporaryVisualizationResults
                    } else {
                        // The prerequisite cache is feature-scoped. Invalidate values left by a
                        // previous instance before calculating this fallback visualization.
                        attributeEstimationPipeline.clearPrerequisites()
                        updateFeatureResults = try makeVisualizationResults(for: currentFeature)
                    }
                }
            }
            try manager.updateFeature(
                accessibilityFeatureClass: currentClass,
                selection: selection,
                updateFeatureResults: updateFeatureResults,
                surfaceDisruptionOverlaySelection: currentSurfaceDisruptionOverlaySelection()
            )
        } catch {
            managerStatusViewModel.update(isFailed: true, error: error, shouldDismiss: false)
        }
    }

    private func makeVisualizationResults(
        for accessibilityFeature: MappedEditableAccessibilityFeature
    ) throws -> AnnotationImageFeatureUpdateResults {
        let worldPoints = try attributeEstimationPipeline.getCachedWorldPoints(
            accessibilityFeature: accessibilityFeature
        )
        let plane = try attributeEstimationPipeline.getCachedAlignedPlane(
            accessibilityFeature: accessibilityFeature,
            worldPoints: worldPoints
        )
        let projectedPlane = try attributeEstimationPipeline.getCachedProjectedPlane(
            accessibilityFeature: accessibilityFeature,
            plane: plane
        )
        let damageDetectionResults = try attributeEstimationPipeline.getCachedDamageDetectionResults(
            accessibilityFeature: accessibilityFeature
        )
        let surfaceIntegrityWindowAnalysis = try? attributeEstimationPipeline
            .getCachedSurfaceIntegrityWindowAnalysis(
                accessibilityFeature: accessibilityFeature
            )
        return AnnotationImageFeatureUpdateResults(
            plane: plane,
            projectedPlane: projectedPlane,
            damageDetectionResults: damageDetectionResults,
            surfaceIntegrityWindowAnalysis: surfaceIntegrityWindowAnalysis
        )
    }

    private func isSurfaceDisruptionReviewEligible(
        for featureClass: AccessibilityFeatureClass
    ) -> Bool {
        isSurfaceDisruptionReviewAvailable(
            featureClass: featureClass,
            selectedAttributes: selectedAttributesByClass[featureClass, default: []],
            analysis: temporaryVisualizationResults?.surfaceIntegrityWindowAnalysis
        )
    }

    private func currentSurfaceDisruptionOverlaySelection() -> SurfaceDisruptionOverlaySelection? {
        return makeSurfaceDisruptionOverlaySelection(
            regions: surfaceDisruptionViewModel.regions,
            reviewScope: surfaceDisruptionViewModel.reviewScope,
            selectedRegionID: surfaceDisruptionViewModel.currentRegionID,
            isSelectionVisible: surfaceDisruptionViewModel.reviewMode == .disruptions,
            decisionForRegion: surfaceDisruptionViewModel.effectiveDecision
        )
    }

    private func refreshSurfaceDisruptionOverlay() {
        handleOnInstanceChange(
            oldIndex: featureSelectionViewModel.currentIndex,
            newIndex: featureSelectionViewModel.currentIndex
        )
    }
    
    private func confirmAnnotation() {
        Task {
            do {
                let apiChangesetUploadResults = try await uploadFeatures()
                if let apiChangesetUploadResults, apiChangesetUploadResults.failedFeatureUploads > 0 {
                    throw AnnotationViewError.apiChangesetUploadFailed(apiChangesetUploadResults)
                }
                try moveToNextClass()
            } catch AnnotationViewError.classIndexOutofBounds {
                managerStatusViewModel.update(isFailed: true, error: AnnotationViewError.classIndexOutofBounds)
            } catch AnnotationViewError.apiChangesetUploadFailed(let results) {
                apiChangesetUploadStatusViewModel.update(apiChangesetUploadResults: results)
            } catch {
                apiChangesetUploadStatusViewModel.update(
                    isFailed: true,
                    errorMessage: AnnotationViewConstants.Texts.apiChangesetUploadStatusAlertGenericMessageKey
                )
            }
        }
    }
    
    /// Fetches the latest map data for the current location and workspace, and updates the sharedAppData's currentMappingData.
    /// This ensures that the most up-to-date map data is used for the next class's annotation, in case there were any changes from the previous upload.
    /// May be used as a fail-safe if API changeset upload fails, to ensure that the user is working with the latest map data. If the upload is successful, the map data is already updated in the sharedAppData within the uploadFeatures function, so this would just be an extra fetch that may not be necessary.
    private func refreshMap() async throws {
        guard let workspaceId = workspaceViewModel.workspaceId else {
            throw ARCameraViewError.workspaceConfigurationFailed
        }
        guard let accessToken = userStateViewModel.getAccessToken() else {
            throw ARCameraViewError.authenticationError
        }
        let mapData = try await WorkspaceService.shared.fetchMapData(
            workspaceId: workspaceId,
            location: captureLocation,
            radius: SharedAppConstants.WorkspaceConstants.fetchRadiusInMeters,
            accessToken: accessToken,
            environment: userStateViewModel.selectedEnvironment
        )
        sharedAppData.currentMappingData.replace(
            osmMapDataResponse: mapData,
            accessibilityFeatureClasses: selectedClasses
        )
    }
    
    private func moveToNextClass() throws {
        if isCurrentIndexLast() {
            self.dismiss()
            return
        }
        /// Move to next class
        guard let currentCaptureDataRecord = sharedAppData.currentCaptureDataRecord,
              let currentClassIndex = featureClassSelectionViewModel.currentIndex else {
            throw AnnotationViewError.invalidCaptureDataRecord
        }
        let segmentedClasses = currentCaptureDataRecord.imageData.captureImageDataResults.segmentedClasses
        try featureClassSelectionViewModel.setCurrent(index: currentClassIndex + 1, classes: segmentedClasses)
    }
    
    private func uploadFeatures() async throws -> APIChangesetUploadResults? {
        guard let currentCaptureDataRecord = sharedAppData.currentCaptureDataRecord else {
            throw AnnotationViewError.invalidCaptureDataRecord
        }
        guard let workspaceId = workspaceViewModel.workspaceId,
              let changesetId = workspaceViewModel.changesetId else {
            throw AnnotationViewError.workspaceConfigurationFailed
        }
        guard let accessToken = userStateViewModel.getAccessToken() else {
            throw AnnotationViewError.authenticationError
        }
        guard let accessibilityFeatureClass = featureClassSelectionViewModel.currentClass else {
            throw AnnotationViewError.classIndexOutofBounds
        }
        let featuresToUpload = featuresKeptForUpload(
            featureSelectionViewModel.instances,
            for: accessibilityFeatureClass
        )
        guard !featuresToUpload.isEmpty else {
            return nil
        }
        try applyAcceptedSurfaceDisruptionArea(
            surfaceDisruptionViewModel.acceptedAreaSquareMeters,
            to: featuresToUpload,
            isAttributeSelected: selectedAttributesByClass[accessibilityFeatureClass, default: []]
                .contains(.surfaceDisruptionArea)
        )
        let apiChangesetUploadInputs = APIChangesetUploadInputs(
            workspaceId: workspaceId,
            changesetId: changesetId,
            accessibilityFeatureClass: accessibilityFeatureClass,
            captureData: currentCaptureDataRecord,
            captureLocation: captureLocation,
            accessToken: accessToken,
            environment: userStateViewModel.selectedEnvironment
        )
        let apiChangesetUploadResults = try await apiChangesetUploadController.uploadFeatures(
            accessibilityFeatures: featuresToUpload,
            currentMappedFeaturesData: sharedAppData.currentMappedFeaturesData,
            inputs: apiChangesetUploadInputs
        )
        guard let mappedAccessibilityFeatures = apiChangesetUploadResults.accessibilityFeatures,
              let mappedElements = apiChangesetUploadResults.oswElements else {
            throw AnnotationViewError.apiChangesetUploadFailed(apiChangesetUploadResults)
        }
        sharedAppData.currentMappedFeaturesData.updateFeatures(mappedAccessibilityFeatures, for: accessibilityFeatureClass)
        sharedAppData.currentMappingData.updateFeatures(mappedElements, for: accessibilityFeatureClass)
        
        addFeaturesToCurrentDataset(
            captureImageData: currentCaptureDataRecord.imageData,
            featuresToUpload: featuresToUpload, mappedAccessibilityFeatures: mappedAccessibilityFeatures
        )
        
        sharedAppData.isUploadReady = true
        return apiChangesetUploadResults
    }
    
    private func addFeaturesToCurrentDataset(
        captureImageData: any CaptureImageDataProtocol,
        featuresToUpload: [any AccessibilityFeatureProtocol],
        mappedAccessibilityFeatures: [any AccessibilityFeatureProtocol]
    ) {
        Task {
            do {
                try sharedAppData.currentDatasetEncoder?.addFeatures(
                    features: featuresToUpload, frameNumber: captureImageData.id, timestamp: captureImageData.timestamp
                )
                try sharedAppData.currentDatasetEncoder?.addFeatures(
                    features: mappedAccessibilityFeatures, frameNumber: captureImageData.id, timestamp: captureImageData.timestamp
                )
            } catch {
                print("Error adding feature data to dataset encoder: \(error)")
            }
        }
    }
}
