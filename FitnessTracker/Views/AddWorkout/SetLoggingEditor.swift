import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect
import UIKit

private final class EditorDismissGate {
    var isBlocked = false
    weak var scrollView: UIScrollView?
}

private struct SetListScrollRequest: Equatable {
    let focus: FocusIndex?
    let setCount: Int
}

/// Both the set cards and the floating pane use these measurements.
struct SetEditorLayout: Equatable {
    let size: CGSize
    let verticalSizeClass: UserInterfaceSizeClass?
    let dynamicTypeSize: DynamicTypeSize

    var isCompact: Bool {
        !dynamicTypeSize.isAccessibilitySize
            && (verticalSizeClass == .compact || (size.height > 0 && size.height < 540))
    }

    var horizontalMargin: CGFloat {
        isCompact ? FormLayoutMetrics.compactScreenMargin : FormLayoutMetrics.screenMargin
    }

    let cardMargin: CGFloat = 6

    var usesSidePanel: Bool {
        size.width >= (dynamicTypeSize.isAccessibilitySize ? 1000 : 700)
    }

    var width: CGFloat {
        let availableWidth = max(0, size.width - cardMargin * 2)
        return usesSidePanel ? min(420, availableWidth * 0.44) : availableWidth
    }

    var contentHeight: CGFloat {
        SetLoggingEditorMetrics.height(compact: isCompact, accessibility: dynamicTypeSize.isAccessibilitySize)
    }

    var paneHeight: CGFloat {
        guard size.height > 0 else { return contentHeight }
        let availableHeight = usesSidePanel ? size.height : size.height * 0.65
        return min(contentHeight, max(0, availableHeight))
    }
}

struct SetEditorListContext {
    let bottomInset: CGFloat
    let rowFocusDeemphasis: (Int) -> CGFloat
    let dismiss: () -> Void
}

/// Owns the fixed-size editor and coordinates its transition with the underlying list.
struct SetLoggingEditor<Header: View, Records: View>: View {
    @ObservedObject var viewModel: SetLoggingViewModel
    let layout: SetEditorLayout
    let sessionStatus: Header
    let records: (SetEditorListContext) -> Records

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isProtectingSheetDismissal = false
    @State private var sheetDismissProtectionGeneration = 0
    @State private var editorDismissOffset: CGFloat = 0
    @State private var editorDismissIsTracking = false
    @State private var editorDismissIsCommitting = false
    @State private var editorDismissGate = EditorDismissGate()
    @State private var setListScrollTarget = SetListScrollTarget()
    @State private var editorBottomSafeAreaInset: CGFloat = 0

    var body: some View {
        content
            .allowsHitTesting(!editorDismissIsCommitting)
            .interactiveDismissDisabled(
                viewModel.focusedFieldType != nil || isProtectingSheetDismissal
            )
            .onAppear { scrollFocusedSet() }
            .onChange(of: viewModel.currentFocusIndexState) { _, _ in
                scrollFocusedSet()
                guard !editorDismissIsCommitting else { return }
                editorDismissGate.isBlocked = false
                resetEditorDismissInteraction()
            }
            .onChange(of: layout) { _, _ in scrollFocusedSet() }
    }

    @ViewBuilder
    private var content: some View {
        ZStack {
            SkeuomorphicScreenBackground()
            GeometryReader { geometry in
                ZStack(alignment: .bottomTrailing) {
                    recordListContainer
                        .padding(.trailing, viewModel.focusedFieldType != nil && layout.usesSidePanel
                                 ? layout.width + layout.horizontalMargin : 0)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if viewModel.focusedFieldType != nil {
                        editorPanelContainer(bottomSafeAreaInset: geometry.safeAreaInsets.bottom)
                            .frame(width: layout.width, height: layout.paneHeight)
                            .padding(.horizontal, layout.cardMargin)
                            .transition(editorTransition)
                            .zIndex(1)
                    }
                }
                .animation(editorPresentationAnimation, value: viewModel.isFocused)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .onChange(of: geometry.safeAreaInsets.bottom, initial: true) { _, inset in
                    editorBottomSafeAreaInset = inset
                }
            }
        }
    }

    private var editorPresentationAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.34, dampingFraction: 0.9)
    }

    private var editorTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .offset(y: editorDismissTargetOffset)
    }

    private func rowFocusDeemphasis(at index: Int) -> CGFloat {
        guard let focusedIndex = viewModel.currentFocusIndexState?.setIndex,
              index != focusedIndex else { return 0 }
        // Follow the same interactive progress as the keyboard, including a
        // cancelled pull, so the surrounding sets never snap back into focus.
        return max(0, 1 - editorDismissOffset / max(1, editorDismissTargetOffset))
    }

    private var editorListBottomInset: CGFloat {
        guard viewModel.focusedFieldType != nil, !layout.usesSidePanel else { return 12 }
        return layout.paneHeight + 12
    }

    private func editorPanelContainer(bottomSafeAreaInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                focusedEditor
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("setLogging.editorScrollView")
            .introspect(.scrollView, on: .iOS(.v26...)) { scrollView in
                editorDismissGate.scrollView = scrollView
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: FormLayoutMetrics.heroCornerRadius, style: .continuous))
        .background(alignment: .top) {
            WorkoutFormEditorBackground(cornerRadius: FormLayoutMetrics.heroCornerRadius)
                // Extend only the backing beneath the home indicator; keys
                // and the scroll viewport remain inside the safe area.
                .padding(.bottom, -bottomSafeAreaInset)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, dismissFocusedEditor)
        .accessibilityAction(named: "Dismiss editor", dismissFocusedEditor)
        .accessibilityIdentifier("setLogging.editorPane")
        .offset(y: editorDismissOffset)
        .background {
            // Keep the observation region stationary while the whole panel
            // follows the finger and its content hands scrolling off to dismissal.
            EditorDismissPanObserver(
                isBlocked: { editorDismissGate.isBlocked },
                scrollView: { editorDismissGate.scrollView },
                listView: { setListScrollTarget.list },
                onChanged: updateEditorDismiss,
                onEnded: finishEditorDismissDrag
            )
        }
    }

    @ViewBuilder
    private var recordListContainer: some View {
        VStack(spacing: 0) {
            sessionStatus
            records(SetEditorListContext(
                bottomInset: editorListBottomInset,
                rowFocusDeemphasis: rowFocusDeemphasis,
                dismiss: dismissFocusedEditor
            ))
                // The collection-view observer also handles live pane resizing on
                // iOS 27. Its attachment is optional if the native hierarchy changes.
                .introspect(.list, on: .iOS(.v26...)) { list in
                    setListScrollTarget.attach(list)
                }
                .onChange(of: editorListBottomInset, initial: true) { _, height in
                    setListScrollTarget.updateBottomOcclusion(height)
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
    }

    private func scrollFocusedSet() {
        guard let index = viewModel.currentFocusIndexState?.setIndex,
              viewModel.sets.indices.contains(index) else {
            setListScrollTarget.focus(nil, animated: false)
            return
        }
        // Only the history editor has an exercise heading and end time in the list.
        let precedingRows = (viewModel.shouldShowEndTimeEditor ? 2 : 0)
            + (viewModel.isEmptyStateForAIRecommendation ? 1 : 0)
        let path = IndexPath(item: index + precedingRows, section: 0)
        setListScrollTarget.focus(path, animated: !reduceMotion && !editorDismissIsTracking)
    }

    private var focusedEditor: some View {
        VStack(spacing: 0) {
            focusedEditorContent
        }
        .frame(
            maxWidth: .infinity,
            minHeight: layout.contentHeight,
            maxHeight: layout.contentHeight,
            alignment: .top
        )
        .clipped()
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
    }

    @ViewBuilder
    private var focusedEditorContent: some View {
        if viewModel.focusedFieldType == .weight,
           let weightBinding = viewModel.focusedWeightValueBinding
        {
            WeightPlatePicker(
                weightInLbs: weightBinding,
                editorHeight: layout.contentHeight,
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
                editorHeight: layout.contentHeight
            )
            .onNext {
                viewModel.onNumberPadReturn()
            }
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
            editorDismissOffset = min(editorDismissTargetOffset, max(0, value.translation))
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
        if !cancelled, !editorDismissGate.isBlocked,
           value.shouldDismiss(travel: editorDismissTargetOffset) {
            commitEditorDismiss(releaseVelocity: value.velocity)
        } else {
            let timing = EditorDismissTiming(
                distance: editorDismissOffset, travel: editorDismissTargetOffset, velocity: -value.velocity
            )
            withAnimation(reduceMotion ? nil : timing.animation) {
                editorDismissOffset = 0
            }
        }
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
        let timing = EditorDismissTiming(
            distance: targetOffset - editorDismissOffset, travel: targetOffset, velocity: releaseVelocity
        )

        // Return any extra list scroll space while the pane is leaving, so
        // removing its inset at the end cannot snap the set rows downward.
        setListScrollTarget.prepareForEditorDismissal(bottomInset: 12, timing: timing)

        withAnimation(
            timing.animation,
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

    private var editorDismissTargetOffset: CGFloat {
        max(1, layout.paneHeight + editorBottomSafeAreaInset)
    }
}
