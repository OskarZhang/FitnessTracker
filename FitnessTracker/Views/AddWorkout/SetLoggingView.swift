import SwiftUI
import SwiftUIIntrospect
import UIKit

private final class EditorDismissGate {
    var isBlocked = false
}

private final class SetListScrollTarget {
    weak var list: UICollectionView?
    private var layoutObserver: LayoutObserver?
    private var contentObservation: NSKeyValueObservation?
    private var insetObservation: NSKeyValueObservation?
    private var focusedItem: IndexPath?
    private var viewportSize: CGSize = .zero
    private var viewportInsets: UIEdgeInsets = .zero

    func attach(_ list: UICollectionView) {
        guard self.list !== list else { return }
        layoutObserver?.removeFromSuperview()
        self.list = list
        let observer = LayoutObserver(frame: CGRect(origin: .zero, size: list.bounds.size))
        observer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        observer.isUserInteractionEnabled = false
        observer.onResize = { [weak self] in self?.viewportDidChange() }
        list.addSubview(observer)
        layoutObserver = observer
        contentObservation = list.observe(\.contentSize, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue != change.newValue else { return }
            self?.revealAfterLayout()
        }
        insetObservation = list.observe(\.adjustedContentInset, options: [.old, .new]) { [weak self] _, change in
            guard change.oldValue != change.newValue else { return }
            self?.revealAfterLayout()
        }
        revealAfterLayout()
    }

    func focus(_ item: IndexPath?, animated: Bool) {
        focusedItem = item
        reveal(animated: animated)
    }

    private func revealAfterLayout() {
        // SwiftUI reports its target size before the underlying collection view
        // finishes resizing. Wait for UIKit's layout before adjusting its offset.
        DispatchQueue.main.async { [weak self] in self?.reveal(animated: false) }
    }

    private func viewportDidChange() {
        guard let list,
              viewportSize != list.bounds.size || viewportInsets != list.adjustedContentInset else { return }
        viewportSize = list.bounds.size
        viewportInsets = list.adjustedContentInset
        revealAfterLayout()
    }

    private func reveal(animated: Bool) {
        guard let list, let focusedItem else { return }
        list.layoutIfNeeded()
        guard focusedItem.section < list.numberOfSections,
              focusedItem.item < list.numberOfItems(inSection: focusedItem.section) else { return }
        list.scrollToItem(at: focusedItem, at: .centeredVertically, animated: animated)
    }

    private final class LayoutObserver: UIView {
        var onResize: (() -> Void)?
        private var previousSize: CGSize = .zero

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != previousSize else { return }
            previousSize = bounds.size
            onResize?()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            onResize?()
        }
    }
}

private struct SetListScrollRequest: Equatable {
    let focus: FocusIndex?
    let setCount: Int
}

struct SetLoggingView: View {

    let lightImpact = UIImpactFeedbackGenerator(style: .light)
    let confirmationImpact = UIImpactFeedbackGenerator(style: .heavy)
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showAIGenerationOptions = false
    @State private var isProtectingSheetDismissal = false
    @State private var sheetDismissProtectionGeneration = 0
    @State private var editorDismissOffset: CGFloat = 0
    @State private var presentedEditorHeight: CGFloat = 0
    @State private var editorDismissIsTracking = false
    @State private var editorDismissIsCommitting = false
    @State private var editorDismissGate = EditorDismissGate()
    @State private var setListScrollTarget = SetListScrollTarget()
    @ObservedObject var viewModel: SetLoggingViewModel
    let onSave: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    init(viewModel: SetLoggingViewModel, onSave: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onSave = onSave
    }

    var body: some View {
        addSetView
            .navigationTitle(viewModel.isInAddMode ? "Log sets" : "Edit workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.visible, for: .navigationBar)
            .allowsHitTesting(!editorDismissIsCommitting)
            .interactiveDismissDisabled(
                viewModel.focusedFieldType != nil || isProtectingSheetDismissal
            )
            .onAppear {
                viewModel.onAppear()
                updateEditorPresentation()
            }
            .onDisappear {
                viewModel.loseFocus()
                if viewModel.persistPendingSessionIfNeeded() {
                    SetLoggingSessionStore.requestRestoreOnNextLaunch(ownerSessionID: AppProcessSession.currentID)
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .inactive || newPhase == .background else { return }
                if viewModel.persistPendingSessionIfNeeded() {
                    SetLoggingSessionStore.requestRestoreOnNextLaunch(ownerSessionID: AppProcessSession.currentID)
                }
            }
            .onChange(of: viewModel.focusedFieldType) { _, _ in
                updateEditorPresentation()
                guard !editorDismissIsCommitting else { return }
                editorDismissGate.isBlocked = false
                resetEditorDismissInteraction()
            }
            .onChange(of: verticalSizeClass) { _, _ in updateEditorPresentation() }
            .onChange(of: dynamicTypeSize) { _, _ in updateEditorPresentation() }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if viewModel.focusedFieldType != nil {
                        Button("Done", action: dismissFocusedEditor)
                            .fontWeight(.semibold)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("setLogging.dismissEditorButton")
                    } else if viewModel.shouldShowAIToolbarButton {
                        Button {
                            confirmationImpact.impactOccurred()
                            showAIGenerationOptions = true
                        } label: {
                            if viewModel.isGeneratingRecommendations {
                                ProgressView()
                            } else {
                                Label("AI", systemImage: "sparkles")
                            }
                        }
                        .accessibilityIdentifier("setLogging.aiToolbarButton")
                        .accessibilityLabel("Generate with AI")
                        .tint(WorkoutFormHardware.accent)
                        .disabled(viewModel.isGeneratingRecommendations)
                    }
                }
            }
            .confirmationDialog("Generate with AI", isPresented: $showAIGenerationOptions, titleVisibility: .visible) {
                Button("Append Recommended Sets") {
                    viewModel.generateWeightAndSetSuggestion(insertionMode: .append)
                }
                Button("Replace Current Sets", role: .destructive) {
                    viewModel.generateWeightAndSetSuggestion(insertionMode: .replace)
                }
                Button("Cancel", role: .cancel) { }
            }
            .alert("Couldn't create sets", isPresented: Binding(
                get: { viewModel.recommendationError != nil },
                set: { if !$0 { viewModel.recommendationError = nil } }
            )) {
                Button("OK", role: .cancel) { viewModel.recommendationError = nil }
            } message: {
                Text(viewModel.recommendationError ?? "")
            }
    }
    
    @ViewBuilder
    var addSetView: some View {
        ZStack {
            SkeuomorphicScreenBackground()

            if usesCompactEditorLayout {
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        recordListContainer
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        inputAndSavePanel
                            .frame(width: geometry.size.width / 2)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .background(WorkoutFormHardware.raisedSurface(for: colorScheme))
                            .overlay(alignment: .leading) { panelDivider.frame(width: 1) }
                    }
                }
            } else {
                recordListContainer
                    .safeAreaInset(edge: .bottom, spacing: 0) { inputAndSavePanel }
            }
        }
    }

    private var inputAndSavePanel: some View {
        VStack(spacing: 0) {
            focusedEditor
            if viewModel.focusedFieldType != nil {
                panelDivider
                    .frame(height: 1)
                    .padding(.horizontal, editorHorizontalMargin)
            }
            bottomActionRow
        }
        .dynamicTypeSize(...(usesCompactEditorLayout ? DynamicTypeSize.xxxLarge : .accessibility5))
        .background {
            WorkoutFormHardware.raisedSurface(for: colorScheme)
                .ignoresSafeArea(edges: .bottom)
        }
        .overlay(alignment: .top) { panelDivider.frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setLogging.inputAndSavePanel")
    }

    private var panelDivider: some View {
        Rectangle().fill(WorkoutFormHardware.hairline(for: colorScheme).opacity(0.65))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var recordListContainer: some View {
        recordGridView
            .introspect(.list, on: .iOS(.v26)) { list in
                setListScrollTarget.attach(list)
            }
            .task(id: SetListScrollRequest(
                focus: viewModel.currentFocusIndexState,
                setCount: viewModel.sets.count
            )) {
                await Task.yield()
                guard !Task.isCancelled else { return }
                scrollFocusedSet()
            }
    }

    private func scrollFocusedSet() {
        guard let index = viewModel.currentFocusIndexState?.setIndex,
              viewModel.sets.indices.contains(index) else {
            setListScrollTarget.focus(nil, animated: false)
            return
        }
        // The heading and optional edit/AI rows precede the sets in this section.
        let precedingRows = 1 + (viewModel.shouldShowEndTimeEditor ? 1 : 0)
            + (viewModel.isEmptyStateForAIRecommendation ? 1 : 0)
        let path = IndexPath(item: index + precedingRows, section: 0)
        setListScrollTarget.focus(path, animated: !reduceMotion && !editorDismissIsTracking)
    }

    private func updateEditorPresentation() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24), completionCriteria: .removed) {
            presentedEditorHeight = viewModel.focusedFieldType == nil ? 0 : focusedEditorHeight
        } completion: {
            // The dock's animated safe-area inset is now final. UIKit can place
            // the selected row using the visible area above the input controls.
            scrollFocusedSet()
        }
    }

    @ViewBuilder
    private var focusedEditor: some View {
        if viewModel.focusedFieldType != nil {
            focusedEditorContent
                .frame(
                    maxWidth: .infinity,
                    minHeight: focusedEditorHeight,
                    maxHeight: focusedEditorHeight,
                    alignment: .top
                )
                .frame(height: max(0, presentedEditorHeight - editorDismissOffset), alignment: .top)
                .clipped()
                .background {
                    EditorDismissPanObserver(
                        isBlocked: { editorDismissGate.isBlocked },
                        onChanged: updateEditorDismiss,
                        onEnded: finishEditorDismissDrag
                    )
                }
                .padding(.horizontal, usesCompactEditorLayout ? 0 : 10)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(
                    viewModel.focusedFieldType == .weight
                        ? "Weight editor"
                        : "Repetition editor"
                )
                .accessibilityValue(
                    viewModel.focusedFieldType == .weight ? "weight" : "reps"
                )
                .accessibilityIdentifier("setLogging.editorSurface")
                .accessibilityAction(.escape) {
                    dismissFocusedEditor()
                }
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var focusedEditorContent: some View {
        if viewModel.focusedFieldType == .weight,
           let weightBinding = viewModel.focusedWeightValueBinding
        {
            WeightPlatePicker(
                weightInLbs: weightBinding,
                editorHeight: focusedEditorHeight,
                onInteractionChanged: setEditorDismissBlocked
            )
            .id(viewModel.focusedSetID)
        } else if viewModel.focusedFieldType == .rep,
                  let valueBinding = viewModel.numberPadValueBinding
        {
            NumberPad(
                type: .rep,
                value: valueBinding,
                editMode: $viewModel.editMode,
                editorHeight: focusedEditorHeight
            )
            .onNext {
                viewModel.onNumberPadReturn()
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("setLogging.numberPad")
        }
    }

    private func setEditorDismissBlocked(_ isBlocked: Bool) {
        editorDismissGate.isBlocked = isBlocked
    }

    private func dismissFocusedEditor() {
        guard viewModel.focusedFieldType != nil,
              !editorDismissGate.isBlocked,
              !editorDismissIsCommitting
        else { return }

        commitEditorDismiss(releaseVelocity: 0)
    }

    private func updateEditorDismiss(_ value: EditorDismissDragValue) {
        guard viewModel.focusedFieldType != nil,
              !editorDismissGate.isBlocked,
              !editorDismissIsCommitting
        else { return }

        editorDismissIsTracking = true
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            editorDismissOffset = rubberBandedEditorOffset(for: value.translation)
        }
    }

    private func finishEditorDismissDrag(
        _ value: EditorDismissDragValue,
        _ cancelled: Bool
    ) {
        guard viewModel.focusedFieldType != nil,
              editorDismissIsTracking,
              !editorDismissIsCommitting
        else { return }

        editorDismissIsTracking = false
        let translation = max(0, value.translation)
        let projectedTranslation = max(0, value.projectedTranslation)
        let shouldDismiss = !cancelled
            && !editorDismissGate.isBlocked
            && (translation >= 78 || projectedTranslation >= 118)

        guard shouldDismiss else {
            withAnimation(
                reduceMotion
                    ? nil
                    : .spring(response: 0.34, dampingFraction: 0.84)
            ) {
                editorDismissOffset = 0
            }
            return
        }

        let projectedVelocity = max(
            0,
            (projectedTranslation - translation) / 0.16
        )
        commitEditorDismiss(releaseVelocity: projectedVelocity)
    }

    private func commitEditorDismiss(releaseVelocity: CGFloat) {
        guard viewModel.focusedFieldType != nil,
              !editorDismissIsCommitting
        else { return }

        sheetDismissProtectionGeneration += 1
        let generation = sheetDismissProtectionGeneration
        isProtectingSheetDismissal = true
        editorDismissIsCommitting = true
        editorDismissIsTracking = false

        guard !reduceMotion else {
            finishCommittedEditorDismissal(generation: generation)
            return
        }

        let targetOffset = editorDismissTargetOffset
        let remainingDistance = max(1, targetOffset - editorDismissOffset)
        let completionSpeed = max(1_350, releaseVelocity)
        let duration = min(0.3, max(0.16, remainingDistance / completionSpeed))

        withAnimation(
            .easeOut(duration: duration),
            completionCriteria: .logicallyComplete
        ) {
            editorDismissOffset = targetOffset
        } completion: {
            finishCommittedEditorDismissal(generation: generation)
        }
    }

    private func finishCommittedEditorDismissal(generation: Int) {
        guard editorDismissIsCommitting else { return }

        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            viewModel.loseFocus()
            editorDismissOffset = 0
            editorDismissIsTracking = false
            editorDismissIsCommitting = false
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            guard sheetDismissProtectionGeneration == generation else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                isProtectingSheetDismissal = false
            }
        }
    }

    private func resetEditorDismissInteraction() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            editorDismissOffset = 0
            editorDismissIsTracking = false
            editorDismissIsCommitting = false
        }
    }

    private func rubberBandedEditorOffset(for rawTranslation: CGFloat) -> CGFloat {
        let translation = max(0, rawTranslation)
        let directTrackingLimit: CGFloat = usesCompactEditorLayout ? 150 : 250
        guard translation > directTrackingLimit else { return translation }

        let overflow = translation - directTrackingLimit
        let resistanceDimension: CGFloat = usesCompactEditorLayout ? 150 : 220
        let resistedOverflow = resistanceDimension
            * (1 - 1 / (overflow * 0.55 / resistanceDimension + 1))
        return directTrackingLimit + resistedOverflow
    }

    private var editorDismissTargetOffset: CGFloat {
        focusedEditorHeight + (usesCompactEditorLayout ? 100 : 150)
    }

    private var focusedEditorHeight: CGFloat {
        SetLoggingEditorMetrics.height(
            compact: usesCompactEditorLayout,
            accessibility: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var usesCompactEditorLayout: Bool {
        verticalSizeClass == .compact
            && viewModel.focusedFieldType != nil
    }

    @ViewBuilder
    var recordGridView: some View {
        List {
			Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(viewModel.selectedExercise)
                        .font(.title2.bold())
                        .foregroundStyle(Color(uiColor: .label))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(viewModel.isInAddMode ? "Adjust your sets, then check off each one." : "Update your sets. Only checked sets are saved.")
                        .font(.subheadline)
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .textCase(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
				.frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(
                    .init(
                        top: 0,
                        leading: 0,
                        bottom: 0,
                        trailing: 0
                    )
                )
                if viewModel.shouldShowEndTimeEditor {
                    endTimeEditor
                }
                if viewModel.isEmptyStateForAIRecommendation {
                    aiEmptyStateCard
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(
                            .init(
                                top: 5,
                                leading: 0,
                                bottom: 5,
                                trailing: 0
                            )
                        )
                }
				ForEach(Array(viewModel.sets.enumerated()), id: \.element.id) { index, _ in
					setRecordRow(index)
						.padding(.horizontal, usesCompactEditorLayout ? 8 : 12)
						.padding(.vertical, 7)
                        .workoutFormPanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
						.accessibilityElement(children: .contain)
						.accessibilityIdentifier("setLogging.row.\(index)")
						.listRowSeparator(.hidden)
						.listRowBackground(Color.clear)
						.listRowInsets(
                            .init(
                                top: 5,
                                leading: 0,
                                bottom: 5,
                                trailing: 0
                            )
                        )
						.id(viewModel.sets[index].id)
                }
                .onDelete(perform: viewModel.deleteSet)
            }
            .textCase(nil)
            .listSectionMargins(.horizontal, 0)
            Section {
                Button(action: viewModel.addSet) {
                    Label("Add Set", systemImage: "plus")
						.font(.system(.headline, design: .default, weight: .semibold))
                        .foregroundStyle(Color.primary)
						.frame(maxWidth: .infinity, minHeight: 50)
                }
				.buttonStyle(WorkoutFormButtonStyle(kind: .molded))
                .accessibilityIdentifier("setLogging.addSetButton")
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(
                    .init(
                        top: 8,
                        leading: 0,
                        bottom: 16,
                        trailing: 0
                    )
                )
            }
            .listSectionMargins(.horizontal, 0)
        }
        .listStyle(.plain)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 12, for: .scrollContent)
        .background(Color.clear)
        .padding(.horizontal, editorHorizontalMargin)
    }

    @ViewBuilder
    private var endTimeEditor: some View {
        DatePicker(
            "End time",
            selection: $viewModel.workoutEndedAt,
            displayedComponents: [.date, .hourAndMinute]
        )
        .accessibilityIdentifier("setLogging.endTimePicker")
        .listRowSeparator(.hidden)
        .padding(14)
        .workoutFormPanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
        .listRowBackground(Color.clear)
        .listRowInsets(
            .init(
                top: 5,
                leading: 0,
                bottom: 5,
                trailing: 0
            )
        )
    }

    private var bottomActionRow: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(viewModel.completedSetCount) of \(viewModel.sets.count) sets completed")
                        .font((usesCompactEditorLayout ? Font.caption : .subheadline).weight(.semibold))
                    if viewModel.isInAddMode && viewModel.isStopwatchRunning {
                        stopwatchStatus
                    } else if !usesCompactEditorLayout {
                        Text(viewModel.hasCompletedAnySet ? "Only checked sets will be saved" : (viewModel.sets.contains { $0.reps > 0 } ? "Check a set to enable saving" : "Enter reps, then check a set"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !usesStackedSaveAction { saveButton }
            }
            if usesStackedSaveAction { saveButton }
        }
        .padding(.horizontal, editorHorizontalMargin)
        .padding(.vertical, usesCompactEditorLayout ? 6 : 12)
    }

    private var usesStackedSaveAction: Bool {
        dynamicTypeSize.isAccessibilitySize && !usesCompactEditorLayout
    }

    private var saveButton: some View {
        Button {
            viewModel.saveWorkout()
            if let onSave { onSave() } else { dismiss() }
        } label: {
            Text(viewModel.isInAddMode ? "Save workout" : "Save changes")
                .font((usesCompactEditorLayout ? Font.caption : .subheadline).weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, usesCompactEditorLayout ? 12 : 16)
                .frame(maxWidth: usesStackedSaveAction ? .infinity : nil, minHeight: 48)
        }
        .buttonStyle(WorkoutFormButtonStyle(kind: .accent, cornerRadius: FormLayoutMetrics.controlCornerRadius))
        .disabled(!viewModel.hasCompletedAnySet)
        .accessibilityIdentifier("setLogging.saveButton")
    }

    private var stopwatchStatus: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Label("Rest \(viewModel.formattedStopwatchElapsed(at: context.date))", systemImage: "stopwatch")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("setLogging.stopwatchStatus")
        .accessibilityLabel("Rest stopwatch")
        .accessibilityValue(viewModel.isStopwatchRunning ? viewModel.formattedStopwatchElapsed() : "stopped")
    }

    @ViewBuilder
    private var aiEmptyStateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(WorkoutFormHardware.accent)
                    .font(.headline)
                Text("Build a recommended set")
                    .font(.headline)
            }
            Text("Generate weights and reps from your recent training.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("setLogging.aiEmptyStateText")

            Button {
                viewModel.generateSuggestedSetForEmptyState()
            } label: {
                if viewModel.isGeneratingRecommendations {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 46)
                } else {
                    Text("Generate Set")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
            }
            .buttonStyle(
                WorkoutFormButtonStyle(
                    kind: .accent,
                    cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                        outerRadius: FormLayoutMetrics.cardCornerRadius,
                        inset: 12
                    )
                )
            )
            .disabled(viewModel.isGeneratingRecommendations)
            .accessibilityIdentifier("setLogging.aiEmptyStateGenerateButton")
        }
        .padding(12)
        .workoutFormPanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setLogging.aiEmptyStateCard")
    }

    private func recordColor(at index: Int) -> Color {
        if viewModel.sets[index].isCompleted {
            return .primary
        } else {
            return .primary.opacity(colorScheme == .dark ? 0.76 : 0.68)
        }
    }

    @ViewBuilder
    private func setRecordRow(_ index: Int) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    setLabel(index)
                    Spacer(minLength: 8)
                    completionButton(index)
                }

                HStack(spacing: 12) {
                    recordTextField(index, .weight)
                    recordTextField(index, .rep)
                }
            }
        } else {
            HStack(spacing: usesCompactEditorLayout ? 5 : 8) {
                setLabel(index)
                Spacer(minLength: usesCompactEditorLayout ? 2 : 4)
                recordTextField(index, .weight)
                recordTextField(index, .rep)
                completionButton(index)
            }
        }
    }

    private func setLabel(_ index: Int) -> some View {
        Text("Set \(index + 1)")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(recordColor(at: index))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: usesCompactEditorLayout ? 40 : 44, alignment: .leading)
    }

    private func completionButton(_ index: Int) -> some View {
        let isCompleted = viewModel.sets[index].isCompleted

        return Button {
            guard viewModel.sets[index].reps > 0 else {
                viewModel.setFocus(setIndex: index, type: .rep)
                return
            }
            confirmationImpact.impactOccurred()
            viewModel.toggleSetCompletion(setIndex: index)
        } label: {
            ZStack {
                Circle()
                    .fill(
                        isCompleted
                            ? AppDesignColor.success
                            : WorkoutFormHardware.recessedSurface(for: colorScheme)
                    )
                    .overlay {
                        Circle()
                            .strokeBorder(
                                isCompleted
                                    ? AppDesignColor.success.opacity(0.4)
                                    : Color.secondary.opacity(0.38),
                                lineWidth: 1
                            )
                    }

                Image(systemName: isCompleted ? "checkmark" : "circle")
                    .font(.system(size: isCompleted ? 16 : 14, weight: .bold))
                    .foregroundStyle(
                        isCompleted
                            ? AppDesignColor.successForeground
                            : Color.secondary
                    )
            }
            .frame(
                width: FormLayoutMetrics.minimumHitTarget,
                height: FormLayoutMetrics.minimumHitTarget
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Set \(index + 1) completion")
        .accessibilityHint(viewModel.sets[index].reps == 0 ? "Opens the rep editor" : "Check this set to include it when saving")
        .accessibilityValue(isCompleted ? "Completed" : "Not completed")
        .accessibilityIdentifier("setLogging.completeSetButton.\(index)")
    }

    @ViewBuilder
    private func recordTextField(_ index: Int, _ type: RecordType) -> some View {
        Button {
            lightImpact.impactOccurred()

            if viewModel.isFocused(at: index, type: type) {
                viewModel.loseFocus()
            } else {
                viewModel.setFocus(setIndex: index, type: type)
            }
        } label: {
			HStack(spacing: 0) {
                Text(recordValue(at: index, type: type))
                    .lineLimit(1)
					.foregroundStyle(
                        viewModel.isFocusedAndOverwriteEnabled(at: index, type: type)
                            ? Color.primary
                            : recordColor(at: index)
                    )
					.font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
					.padding(.horizontal, 8)
					.frame(minHeight: 44)
                Text(type == .weight ? "lb" : type.labelForValue(viewModel.sets[index].reps))
					.font(.caption2.weight(.bold))
                    .foregroundStyle(recordColor(at: index))
                    .padding(.leading, 4)
					.padding(.trailing, 8)
					.frame(minHeight: 44)
            }
            .workoutFormPanel(
                cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                    outerRadius: FormLayoutMetrics.cardCornerRadius,
                    inset: usesCompactEditorLayout ? 8 : 12
                ),
                depth: .recessed,
                active: viewModel.isFocused(at: index, type: type)
            )
        }
        .buttonStyle(RecordInputButtonStyle())
		.frame(width: recordFieldWidth)
        .frame(maxWidth: recordFieldWidth == nil ? .infinity : nil)
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(type == .weight ? "Weight for set \(index + 1)" : "Reps for set \(index + 1)")
        .accessibilityValue(
            type == .weight
                ? "\(recordValue(at: index, type: type)) pounds"
                : "\(viewModel.sets[index].reps) reps"
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(
            type == .weight
                ? "setLogging.weightField.\(index)"
                : "setLogging.repField.\(index)"
        )
    }

    private var recordFieldWidth: CGFloat? {
        if dynamicTypeSize.isAccessibilitySize {
            return nil
        }
        return usesCompactEditorLayout ? 96 : 104
    }

    private var editorHorizontalMargin: CGFloat {
        usesCompactEditorLayout
            ? FormLayoutMetrics.compactScreenMargin
            : FormLayoutMetrics.screenMargin
    }

    private func recordValue(at index: Int, type: RecordType) -> String {
        switch type {
        case .weight:
            return WeightDisplayFormatter.string(fromPounds: viewModel.sets[index].weightInLbs)
        case .rep:
            return "\(viewModel.sets[index].reps)"
        }
    }
}

struct EditorDismissDragValue {
    let translation: CGFloat
    let projectedTranslation: CGFloat
}

struct EditorDismissPanObserver: UIViewRepresentable {
    let isBlocked: () -> Bool
    let onChanged: (EditorDismissDragValue) -> Void
    let onEnded: (EditorDismissDragValue, Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            isBlocked: isBlocked,
            onChanged: onChanged,
            onEnded: onEnded
        )
    }

    func makeUIView(context: Context) -> ObservationView {
        let view = ObservationView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        context.coordinator.observedView = view
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: ObservationView, context: Context) {
        context.coordinator.isBlocked = isBlocked
        context.coordinator.onChanged = onChanged
        context.coordinator.onEnded = onEnded
        context.coordinator.observedView = uiView
        context.coordinator.attach(to: uiView.window)
    }

    static func dismantleUIView(_ uiView: ObservationView, coordinator: Coordinator) {
        uiView.onWindowChange = nil
        coordinator.detach()
    }

    final class ObservationView: UIView {
        var onWindowChange: ((UIWindow?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindowChange?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isBlocked: () -> Bool
        var onChanged: (EditorDismissDragValue) -> Void
        var onEnded: (EditorDismissDragValue, Bool) -> Void
        weak var observedView: UIView?
        weak var attachedWindow: UIWindow?
        private var beganInsideObservedView = false
        private var isTrackingDismissal = false
        private var sequenceIsBlocked = false

        private lazy var panRecognizer: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            recognizer.minimumNumberOfTouches = 1
            recognizer.maximumNumberOfTouches = 1
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            return recognizer
        }()

        init(
            isBlocked: @escaping () -> Bool,
            onChanged: @escaping (EditorDismissDragValue) -> Void,
            onEnded: @escaping (EditorDismissDragValue, Bool) -> Void
        ) {
            self.isBlocked = isBlocked
            self.onChanged = onChanged
            self.onEnded = onEnded
        }

        func attach(to window: UIWindow?) {
            guard attachedWindow !== window else { return }
            attachedWindow?.removeGestureRecognizer(panRecognizer)
            attachedWindow = window
            window?.addGestureRecognizer(panRecognizer)
            beganInsideObservedView = false
            isTrackingDismissal = false
            sequenceIsBlocked = false
        }

        func detach() {
            attachedWindow?.removeGestureRecognizer(panRecognizer)
            attachedWindow = nil
            observedView = nil
            beganInsideObservedView = false
            isTrackingDismissal = false
            sequenceIsBlocked = false
        }

        @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
            guard let window = attachedWindow, let observedView else {
                beganInsideObservedView = false
                return
            }

            let translation = recognizer.translation(in: window)
            switch recognizer.state {
            case .began:
                let location = recognizer.location(in: window)
                let startLocation = CGPoint(
                    x: location.x - translation.x,
                    y: location.y - translation.y
                )
                let observedFrame = observedView.convert(observedView.bounds, to: window)
                beganInsideObservedView = observedFrame.contains(startLocation)
                isTrackingDismissal = false
                sequenceIsBlocked = isBlocked()

            case .changed:
                guard beganInsideObservedView else { return }
                if isBlocked() {
                    sequenceIsBlocked = true
                    if isTrackingDismissal {
                        onEnded(dragValue(for: recognizer, in: window), true)
                        isTrackingDismissal = false
                    }
                    return
                }
                guard !sequenceIsBlocked else { return }
                if !isTrackingDismissal {
                    guard translation.y >= 8,
                          translation.y > abs(translation.x) * 1.12
                    else { return }
                    isTrackingDismissal = true
                }
                onChanged(dragValue(for: recognizer, in: window))

            case .ended:
                defer {
                    beganInsideObservedView = false
                    isTrackingDismissal = false
                    sequenceIsBlocked = false
                }
                if isBlocked() {
                    sequenceIsBlocked = true
                    if beganInsideObservedView, isTrackingDismissal {
                        onEnded(dragValue(for: recognizer, in: window), true)
                    }
                    return
                }
                guard beganInsideObservedView,
                      isTrackingDismissal,
                      !sequenceIsBlocked
                else { return }
                onEnded(dragValue(for: recognizer, in: window), false)

            case .cancelled, .failed:
                if beganInsideObservedView, isTrackingDismissal {
                    onEnded(dragValue(for: recognizer, in: window), true)
                }
                beganInsideObservedView = false
                isTrackingDismissal = false
                sequenceIsBlocked = false

            default:
                break
            }
        }

        private func dragValue(
            for recognizer: UIPanGestureRecognizer,
            in window: UIWindow
        ) -> EditorDismissDragValue {
            let translation = recognizer.translation(in: window).y
            let velocity = recognizer.velocity(in: window).y
            return EditorDismissDragValue(
                translation: translation,
                projectedTranslation: translation + velocity * 0.16
            )
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}

private struct RecordInputButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: configuration.isPressed
            )
    }
}

#Preview {
    SetLoggingView(
		viewModel: SetLoggingViewModel.mocked
    )
}
