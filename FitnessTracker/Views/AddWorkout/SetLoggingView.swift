import SwiftUI
import UIKit

struct SetLoggingView: View {

    let lightImpact = UIImpactFeedbackGenerator(style: .light)
    let confirmationImpact = UIImpactFeedbackGenerator(style: .heavy)
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var setLabelWidth: CGFloat = 44
    @ScaledMetric(relativeTo: .subheadline) private var setNumberDigitWidth: CGFloat = 10

    @State private var showAIGenerationOptions = false
    @State private var showDiscardConfirmation = false
    @State private var showSaveError = false
    @State private var layoutSize: CGSize = .zero
    @State private var recordListWidth: CGFloat = 0
    @ObservedObject var viewModel: SetLoggingViewModel
    let onDiscard: (() -> Void)?
    let onSave: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    init(
        viewModel: SetLoggingViewModel,
        onDiscard: (() -> Void)? = nil,
        onSave: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onDiscard = onDiscard
        self.onSave = onSave
    }

    private var editorLayout: SetEditorLayout {
        SetEditorLayout(size: layoutSize, verticalSizeClass: verticalSizeClass, dynamicTypeSize: dynamicTypeSize)
    }

    var body: some View {
        SetLoggingEditor(
            viewModel: viewModel,
            layout: editorLayout,
            sessionStatus: sessionStatus,
            records: recordGridView
        )
            .navigationTitle(viewModel.isInAddMode ? viewModel.selectedExercise : "Edit workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarVisibility(.visible, for: .navigationBar)
            .onAppear { viewModel.onAppear() }
            .task(id: viewModel.selectedExercise) {
                await ExerciseIconResolver.shared.resolve(viewModel.selectedExercise)
            }
            .onDisappear {
                viewModel.loseFocus()
                viewModel.persistPendingSessionIfNeeded()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .inactive || newPhase == .background else { return }
                if viewModel.persistPendingSessionIfNeeded() {
                    SetLoggingSessionStore.requestRestoreOnNextLaunch(ownerSessionID: AppProcessSession.currentID)
                }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { layoutSize = $0 }
            .toolbar { loggingToolbar }
            .modifier(LoggingToolbarAdaptation())
            .alert("Couldn't save workout", isPresented: $showSaveError) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Your changes are still here. Tap Save to try again.")
            }
            .alert("Discard this workout?", isPresented: $showDiscardConfirmation) {
                Button("Keep logging", role: .cancel) { }
                    .accessibilityIdentifier("setLogging.keepLoggingButton")
                Button("Discard workout", role: .destructive, action: discardWorkout)
                    .accessibilityIdentifier("setLogging.confirmDiscardButton")
            } message: {
                Text("This removes the in-progress \(viewModel.selectedExercise) log and its sets. Other workouts won’t be affected.")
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
    
    @ToolbarContentBuilder
    private var loggingToolbar: some ToolbarContent {
        if viewModel.isInAddMode {
            ToolbarItem(placement: .title) {
                exerciseHeading
                    .font(.headline.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        if #available(iOS 27.0, *) {
            ToolbarItem(placement: .confirmationAction) { saveButton }
                .visibilityPriority(.high)
            if viewModel.isInAddMode {
                ToolbarItem(placement: .primaryAction) {
                    workoutOptionsMenu
                }
                .visibilityPriority(.high)
            }
        } else {
            ToolbarItem(placement: .confirmationAction) { saveButton }
            if viewModel.isInAddMode {
                ToolbarItem(placement: .primaryAction) {
                    workoutOptionsMenu
                }
            }
        }
    }

    private var workoutOptionsMenu: some View {
        Menu {
            if viewModel.focusedFieldType == nil && viewModel.shouldShowAIToolbarButton {
                aiToolbarButton
                Divider()
            }
            Button(role: .destructive) {
                showDiscardConfirmation = true
            } label: {
                Label("Discard workout", systemImage: "trash")
            }
            .accessibilityIdentifier("setLogging.discardButton")
        } label: {
            Label("Workout options", systemImage: "ellipsis")
        }
        .accessibilityHint("Includes the option to discard this unfinished workout")
        .accessibilityIdentifier("setLogging.moreButton")
    }

    private func discardWorkout() {
        guard viewModel.canResume else { return }
        // Finish the session before closing so onDismiss cannot minimize it.
        viewModel.discard()
        if let onDiscard { onDiscard() } else { dismiss() }
    }

    private var aiToolbarButton: some View {
        Button {
            confirmationImpact.impactOccurred()
            showAIGenerationOptions = true
        } label: {
            Label("Generate with AI", systemImage: "sparkles")
        }
        .accessibilityIdentifier("setLogging.aiToolbarButton")
        .disabled(viewModel.isGeneratingRecommendations)
    }

    private var panelDivider: some View {
        Rectangle().fill(FormPalette.hairline(for: colorScheme))
            .accessibilityHidden(true)
    }

    private var exerciseHeading: some View {
        HStack(spacing: 8) {
            if viewModel.isInAddMode || !dynamicTypeSize.isAccessibilitySize {
                ExerciseIcon(name: viewModel.selectedExercise)
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
            }
            Text(viewModel.selectedExercise)
        }
        .foregroundStyle(Color(uiColor: .label))
    }

    @ViewBuilder
    private func recordGridView(editor: SetEditorListContext) -> some View {
        List {
            Section {
                if viewModel.shouldShowEndTimeEditor {
                    exerciseHeading
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(.init(top: 0, leading: editorLayout.horizontalMargin,
                                             bottom: 0, trailing: editorLayout.horizontalMargin))
                    endTimeEditor
                }
                if viewModel.isEmptyStateForAIRecommendation {
                    aiEmptyStateCard
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(
                            .init(
                                top: 5,
                                leading: editorLayout.horizontalMargin,
                                bottom: 5,
                                trailing: editorLayout.horizontalMargin
                            )
                        )
                }
                ForEach(Array(viewModel.sets.enumerated()), id: \.element.id) { index, set in
                    setRecordRow(index, dismiss: editor.dismiss)
                        .padding(.horizontal, setRowHorizontalPadding)
                        .padding(.vertical, 7)
                        .workoutFormPanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
                        .modifier(SetRowFeedback(
                            completed: set.isCompleted,
                            focus: viewModel.currentFocusIndexState,
                            deemphasis: set.isCompleted ? 0 : editor.rowFocusDeemphasis(index)
                        ))
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("setLogging.row.\(index)")
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(
                            .init(
                                top: 5,
                                leading: editorLayout.cardMargin,
                                bottom: 5,
                                trailing: editorLayout.cardMargin
                            )
                        )
                        .swipeActions(edge: .leading) {
                            if viewModel.sets[index].reps > 0 {
                                Button(viewModel.sets[index].isCompleted ? "Undo" : "Complete") {
                                    confirmationImpact.impactOccurred()
                                    viewModel.toggleSetCompletion(setIndex: index)
                                }
                                .tint(WorkoutFormHardware.accent)
                            }
                        }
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
                        leading: editorLayout.cardMargin,
                        bottom: 16,
                        trailing: editorLayout.cardMargin
                    )
                )
            }
            .listSectionMargins(.horizontal, 0)
        }
        .listStyle(.plain)
        .contentMargins(.top, 0, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, editor.bottomInset, for: .scrollContent)
        // Row insets keep the cards and their shadows inside the full-width
        // scroll viewport; section margins override horizontal contentMargins.
        .background(Color.clear)
        .accessibilityIdentifier("setLogging.setList")
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { recordListWidth = $0 }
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
                leading: editorLayout.horizontalMargin,
                bottom: 5,
                trailing: editorLayout.horizontalMargin
            )
        )
    }

    /// Session status belongs to the list, so it stays visible independently of
    /// the input pane and never competes with the keypad for vertical space.
    private var sessionStatus: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                progressStatus
                Spacer(minLength: 0)
                if viewModel.isInAddMode && viewModel.isStopwatchRunning {
                    stopwatchStatus
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                progressStatus
                if viewModel.isInAddMode && viewModel.isStopwatchRunning {
                    stopwatchStatus
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, editorLayout.horizontalMargin)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            panelDivider
                .frame(height: 1)
                .padding(.horizontal, editorLayout.horizontalMargin)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("setLogging.sessionStatus")
    }

    private var progressStatus: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().strokeBorder(Color.secondary.opacity(0.2), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: viewModel.sets.isEmpty ? 0 : CGFloat(viewModel.completedSetCount) / CGFloat(viewModel.sets.count))
                    .stroke(WorkoutFormHardware.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1)
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
            Text("\(viewModel.completedSetCount) / \(viewModel.sets.count)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
            Text("sets")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: true, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Set progress")
        .accessibilityValue("\(viewModel.completedSetCount) of \(viewModel.sets.count) sets completed")
        .accessibilityIdentifier("setLogging.progressStatus")
    }

    private var saveButton: some View {
        Button {
            guard viewModel.saveWorkout() else {
                showSaveError = true
                return
            }
            if let onSave { onSave() } else { dismiss() }
        } label: {
            Label(viewModel.isInAddMode ? "Save workout" : "Save changes", systemImage: "text.book.closed")
                .symbolVariant(.none)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glassProminent)
        .disabled(!viewModel.hasCompletedAnySet)
        .accessibilityIdentifier("setLogging.saveButton")
    }

    private var stopwatchStatus: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Label("Rest \(viewModel.formattedStopwatchElapsed(at: context.date))", systemImage: "stopwatch")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: true)
                .accessibilityElement(children: .ignore)
                .accessibilityIdentifier("setLogging.stopwatchStatus")
                .accessibilityLabel("Rest stopwatch")
                .accessibilityValue(viewModel.formattedStopwatchElapsed(at: context.date))
        }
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
        guard viewModel.sets[index].isCompleted else { return .primary.opacity(0.85) }
        return viewModel.currentFocusIndexState?.setIndex == index ? .primary : .primary.opacity(0.68)
    }

    private func completionHighlight(_ index: Int, visible: Bool) -> some View {
        SetCompletionInk(progress: visible ? 1 : 0, setID: viewModel.sets[index].id)
            .padding(.horizontal, -4)
            .animation(
                reduceMotion ? nil : (visible ? SetCompletionInk.sweep : .easeOut(duration: 0.2)),
                value: visible
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func setRecordRow(_ index: Int, dismiss: @escaping () -> Void) -> some View {
        let completed = viewModel.sets[index].isCompleted
        let editing = viewModel.currentFocusIndexState?.setIndex == index
        if usesStackedSetRows {
            VStack(alignment: .leading, spacing: 12) {
                setLabel(index)
                    .background { completionHighlight(index, visible: completed && editing) }

                HStack(spacing: 12) {
                    recordTextField(index, .weight, dismiss: dismiss)
                    recordTextField(index, .rep, dismiss: dismiss)
                }
                .background { completionHighlight(index, visible: completed && !editing) }
            }
        } else {
            HStack(spacing: setRowSpacing) {
                setLabel(index)
                Spacer(minLength: setRowSpacerWidth)
                recordTextField(index, .weight, dismiss: dismiss)
                recordTextField(index, .rep, dismiss: dismiss)
            }
            .background(alignment: .leading) {
                // Keep the mark behind the label while editing either value.
                completionHighlight(index, visible: completed)
                    .frame(width: editing ? setRowLabelWidth : nil)
            }
        }
    }

    private func setLabel(_ index: Int) -> some View {
        let isCompleted = viewModel.sets[index].isCompleted
        return Text("Set \(index + 1)")
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(recordColor(at: index))
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: setRowLabelWidth, alignment: .leading)
            .accessibilityValue(isCompleted ? "Completed" : "Not completed")
            .accessibilityIdentifier("setLogging.setStatus.\(index)")
    }

    @ViewBuilder
    private func recordTextField(_ index: Int, _ type: RecordType, dismiss: @escaping () -> Void) -> some View {
        let hidePanel = viewModel.sets[index].isCompleted && viewModel.currentFocusIndexState?.setIndex != index
        Button {
            lightImpact.impactOccurred()

            if viewModel.isFocused(at: index, type: type) {
                dismiss()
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
            .frame(maxWidth: .infinity)
            .background {
                Color.clear
                    .workoutFormPanel(
                        cornerRadius: FormLayoutMetrics.concentricCornerRadius(
                            outerRadius: FormLayoutMetrics.cardCornerRadius,
                            inset: editorLayout.isCompact ? 8 : 12
                        ),
                        depth: .recessed,
                        active: viewModel.isFocused(at: index, type: type)
                    )
                    .opacity(hidePanel ? 0 : 1)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 0.17)
                            .delay(hidePanel && type == .rep ? 0.06 : 0),
                        value: hidePanel
                    )
            }
            .contentShape(Rectangle())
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

    private var usesStackedSetRows: Bool {
        dynamicTypeSize.isAccessibilitySize || availableRecordFieldWidth < 80
    }

    private var recordFieldWidth: CGFloat? {
        usesStackedSetRows ? nil : min(128, availableRecordFieldWidth)
    }

    private var availableRecordFieldWidth: CGFloat {
        // Four row children create three gaps. Use the same metrics for fitting
        // and rendering so a minimum field width never pushes a card offscreen.
        let reservedWidth = editorLayout.cardMargin * 2 + setRowHorizontalPadding * 2
            + setRowLabelWidth + setRowSpacing * 3 + setRowSpacerWidth
        return (recordListWidth - reservedWidth) / 2
    }

    private var setRowHorizontalPadding: CGFloat { editorLayout.isCompact ? 8 : 12 }
    private var setRowSpacing: CGFloat { editorLayout.isCompact ? 5 : 8 }
    private var setRowSpacerWidth: CGFloat { editorLayout.isCompact ? 2 : 4 }

    private var setRowLabelWidth: CGFloat {
        let extraDigits = max(0, String(viewModel.sets.count).count - 1)
        return setLabelWidth * (editorLayout.isCompact ? 40.0 / 44.0 : 1)
            + CGFloat(extraDigits) * setNumberDigitWidth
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

private struct SetRowFeedback: ViewModifier {
    let completed: Bool
    let focus: FocusIndex?
    let deemphasis: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let animateCompletion = completed && !reduceMotion
        content
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.34), value: completed)
            .keyframeAnimator(initialValue: CGFloat(1), trigger: completed) { row, scale in
                row.scaleEffect(animateCompletion ? scale : 1)
            } keyframes: { _ in
                CubicKeyframe(0.991, duration: 0.094)
                CubicKeyframe(1, duration: 0.24)
            }
            .blur(radius: deemphasis * 2.4)
            .opacity(1 - deemphasis * 0.25)
            .animation(
                reduceMotion ? .easeOut(duration: 0.12) : .easeInOut(duration: 0.22),
                value: focus
            )
    }
}

/// Draw against stable coordinates and move the nib, so the ink already on the
/// page stays in place. A single translucent wash sits behind the text.
private struct SetCompletionInk: View, Animatable {
    static let sweep = Animation.timingCurve(0.31, 0.04, 0.48, 1, duration: 0.48).delay(0.065)

    var progress: CGFloat
    let setID: UUID
    @Environment(\.colorScheme) private var scheme

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { context, size in
            guard progress > 0, size.width > 1 else { return }
            let p = min(progress, 1)
            let h = min(1.45, size.height / 44)
            let dark = scheme == .dark
            let amber = Color(red: 1, green: 0.49, blue: 0.21)
            // Each set's UUID supplies independent, stable samples. Never roll new
            // values during a sweep, a focus change, or a list redraw.
            let seed = setID.uuid
            func sample(_ byte: UInt8) -> Double { Double(byte) / 127.5 - 1 }
            // Flatten the arc on the shorter, label-only editing surface.
            let span = min(1, size.width / 210)
            let tilt = 0.62 + 0.28 * sample(seed.0)
            let bow = 1.85 * sample(seed.1) * span
            let shoulder = 1.2 + 0.45 * sample(seed.2)
            let phase = Double.pi * sample(seed.3)
            let pressure = 0.93 + 0.27 * sample(seed.4)
            let chisel = 1.97 + 0.45 * sample(seed.5)
            func axis(_ t: Double) -> CGFloat {
                let curve = sin(.pi * t)
                let arch = tilt * (5.25 - 11.8 * t) + bow * curve * curve - shoulder * sin(2 * .pi * t)
                let drift = 0.23 * sin(10 * t + phase)
                return size.height / 2 + h * span * (span * arch + drift)
            }
            func width(_ t: Double) -> CGFloat {
                h * (6.0 + pressure * sin(t * 3.6) - 1.7 * pow(t, 9) + 0.12 * sin(17 * t))
            }
            func tip(_ t: Double, _ v: Double) -> CGPoint {
                let x = t * (size.width - 6 * h) + 3 * h
                let edge = sin(34 * t + phase) * 0.055 + sin(83 * t + v) * 0.05 + 0.045 * sin(153 * t)
                return CGPoint(x: x - v * chisel * h,
                               y: axis(t) + v * width(t) + h * edge)
            }
            // Round only the corners of the chisel, preserving the angled ends.
            let inset = min(p / 2, 1.8 * h / size.width)
            let count = 110
            var band = Path()
            band.move(to: tip(inset, -1))
            for i in 1...count {
                let t = Double(i) / Double(count)
                if t > inset && t < p - inset { band.addLine(to: tip(t, -1)) }
            }
            band.addLine(to: tip(p - inset, -1))
            band.addQuadCurve(to: tip(p, -0.7), control: tip(p, -1))
            band.addLine(to: tip(p, 0.7))
            band.addQuadCurve(to: tip(p - inset, 1), control: tip(p, 1))
            for i in (1...count).reversed() {
                let t = Double(i) / Double(count)
                if t > inset && t < p - inset { band.addLine(to: tip(t, 1)) }
            }
            band.addLine(to: tip(inset, 1))
            band.addQuadCurve(to: tip(0, 0.7), control: tip(0, 1))
            band.addLine(to: tip(0, -0.7))
            band.addQuadCurve(to: tip(inset, -1), control: tip(0, -1))
            band.closeSubpath()
            let wet = sin(p * .pi)
            let wash = amber.opacity((dark ? 0.41 : 0.39) + wet * 0.045)
            context.fill(band, with: .color(wash))
        }
    }
}

private struct LoggingToolbarAdaptation: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.toolbarVerticalCompressionBehavior(.prefersToolbarItems)
        } else {
            content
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
