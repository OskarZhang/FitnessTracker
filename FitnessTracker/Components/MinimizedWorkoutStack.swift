import SwiftUI

/// Unfinished workouts occupy one circle until the user chooses to switch.
struct MinimizedWorkoutStack: View {
    let toolbarEdge: HorizontalEdge?
    let sessions: [SetLoggingViewModel]
    @Binding var isExpanded: Bool
    let availableHeight: CGFloat
    let onResume: (SetLoggingViewModel) -> Void
    let onDiscard: (SetLoggingViewModel) -> Void
    let onAdd: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 68
    @ScaledMetric(relativeTo: .caption) private var headingHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .subheadline) private var addButtonHeight: CGFloat = 44

    private var visibleRowCount: Int {
        if dynamicTypeSize.isAccessibilitySize { return 1 }
        return verticalSizeClass == .compact ? 2 : 3
    }

    private var pickerBottomSpacing: CGFloat {
        toolbarEdge == nil ? MinimizedWorkoutLauncher.floatingSize + 12 : 0
    }

    private var pickerHeight: CGFloat {
        let count = min(sessions.count, visibleRowCount)
        let rows = CGFloat(count) * rowHeight + CGFloat(max(0, count - 1)) * 8
        return min(max(0, availableHeight - pickerBottomSpacing), rows + headingHeight + addButtonHeight + 48)
    }

    var body: some View {
        if toolbarEdge == nil {
            // Group the entire floating stack so the launcher's accessibility
            // bounds never cover the picker as a separate sibling.
            stack.workoutLauncherGroup()
                .accessibilityAction(.escape) { isExpanded = false }
        } else {
            stack.accessibilityAction(.escape) { isExpanded = false }
        }
    }

    private var stack: some View {
        let alignment: Alignment = toolbarEdge == .leading ? .bottomLeading : .bottomTrailing
        let anchor: UnitPoint = toolbarEdge == .leading ? .bottomLeading : .bottomTrailing
        return ZStack(alignment: alignment) {
            if isExpanded && sessions.count > 1 {
                workoutPicker
                    .padding(.bottom, pickerBottomSpacing)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.92, anchor: anchor).combined(with: .opacity))
            }

            if toolbarEdge == nil {
                MinimizedWorkoutLauncher(
                    sessions: sessions, isExpanded: $isExpanded, inToolbar: false,
                    onResume: onResume, onDiscard: onDiscard
                )
                .fixedSize()
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.86), value: isExpanded)
    }

    private var workoutPicker: some View {
        ScrollView {
            VStack(spacing: 12) {
                Text("IN PROGRESS")
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: headingHeight, alignment: .leading)
                    .padding(.horizontal, 6)
                    .accessibilityAddTraits(.isHeader)

                VStack(spacing: 8) {
                    ForEach(sessions, id: \.sessionID) { session in
                        MinimizedWorkoutButton(
                            session: session,
                            style: .row(height: rowHeight),
                            onResume: { onResume(session) },
                            onDiscard: { onDiscard(session) }
                        )
                    }
                }

                Button(action: onAdd) {
                    Label("Add exercise", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(HomeFormHardware.accent)
                        .frame(maxWidth: .infinity, minHeight: addButtonHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Start another exercise while keeping these workouts in progress")
                .accessibilityIdentifier("home.addSupersetExerciseButton")
            }
            .padding(12)
        }
        .scrollIndicators(.visible)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: pickerHeight)
        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? 320 : 288)
        .homeHardwarePanel(cornerRadius: 28, shadowElevation: .floating)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.workoutSwitcherPicker")
    }
}

/// The same actions appear in the vertical toolbar or in the floating overlay.
struct MinimizedWorkoutLauncher: View {
    static let floatingSize: CGFloat = 64

    let sessions: [SetLoggingViewModel]
    @Binding var isExpanded: Bool
    let inToolbar: Bool
    let onResume: (SetLoggingViewModel) -> Void
    let onDiscard: (SetLoggingViewModel) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if sessions.count == 1, let session = sessions.first {
            MinimizedWorkoutButton(
                session: session,
                style: inToolbar ? .toolbar : .floating,
                onResume: { onResume(session) },
                onDiscard: { onDiscard(session) }
            )
        } else if sessions.count > 1 {
            switcherButton
        }
    }

    private var switcherButton: some View {
        let badgeSize: CGFloat = inToolbar ? 20 : 24
        let size: CGFloat = inToolbar ? 48 : Self.floatingSize
        return Button {
            isExpanded.toggle()
        } label: {
            Image(systemName: isExpanded ? "xmark" : "dumbbell.fill")
                .font(.system(size: inToolbar || isExpanded ? 20 : 24,
                              weight: inToolbar ? .medium : .semibold))
                .foregroundStyle(Color.primary)
                .workoutLauncherSurface(inToolbar: inToolbar)
                .overlay(alignment: .topTrailing) {
                    if !isExpanded {
                        Text(sessions.count > 99 ? "99+" : "\(sessions.count)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(HomeFormHardware.accentForeground(for: colorScheme))
                            .frame(width: badgeSize, height: badgeSize)
                            .background(HomeFormHardware.accent, in: Circle())
                            .overlay {
                                if !inToolbar {
                                    Circle().strokeBorder(FormPalette.raised(for: colorScheme), lineWidth: 2)
                                }
                            }
                            .offset(x: inToolbar ? 2 : 0, y: inToolbar ? -2 : 0)
                    }
                }
                .contentShape(Circle())
                .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .frame(width: size, height: size)
        .contentShape(.accessibility, Circle())
        .accessibilityLabel(isExpanded ? "Close workout picker" : "Choose workout")
        .accessibilityValue("\(sessions.count) workouts in progress")
        .accessibilityHint(isExpanded ? "Collapses the workout choices" : "Shows your unfinished exercises on this screen")
        .accessibilityActivationPoint(UnitPoint.center)
        .accessibilityIdentifier("home.workoutSwitcherButton")
    }
}

private struct MinimizedWorkoutButton: View {
    enum Style {
        case floating, toolbar, row(height: CGFloat)
    }

    @ObservedObject var session: SetLoggingViewModel
    let style: Style
    let onResume: () -> Void
    let onDiscard: () -> Void

    private var progress: CGFloat {
        guard !session.sets.isEmpty else { return 0 }
        return CGFloat(session.completedSetCount) / CGFloat(session.sets.count)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            resumeButton(at: context.date)
        }
    }

    private func resumeButton(at date: Date) -> some View {
        Button(action: onResume) {
            switch style {
            case .toolbar:
                progressIcon(inToolbar: true)
                    .workoutLauncherSurface(inToolbar: true)
            case .floating:
                progressIcon()
                    .workoutLauncherSurface(inToolbar: false)
            case let .row(height):
                buttonLabel(at: date, height: height)
                    .homeHardwareRecessed(cornerRadius: 20)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(action: onResume) {
                Label("Resume workout", systemImage: "arrow.up.right")
            }
            Button(role: .destructive, action: onDiscard) {
                Label("Discard workout", systemImage: "trash")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Resume \(session.selectedExercise)")
        .accessibilityValue(accessibilityStatus(at: date))
        .accessibilityHint("Continue logging this exercise")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onResume() }
        .accessibilityIdentifier("home.resumeWorkout.\(session.selectedExercise)")
        .accessibilityAction(named: "Discard workout", onDiscard)
    }

    private func buttonLabel(at date: Date, height: CGFloat) -> some View {
        HStack(spacing: 10) {
            progressIcon()

            VStack(alignment: .leading, spacing: 3) {
                Text(session.selectedExercise)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 7) {
                    Text("\(session.completedSetCount)/\(session.sets.count) sets")
                    if session.isStopwatchRunning {
                        Label(session.formattedStopwatchElapsed(at: date), systemImage: "stopwatch")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.up")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.leading, 8)
        .padding(.trailing, 12)
        .frame(height: height)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func progressIcon(inToolbar: Bool = false) -> some View {
        ZStack {
            Circle()
                .strokeBorder(Color.secondary.opacity(0.2), lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(HomeFormHardware.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(1)
            ExerciseIcon(name: session.selectedExercise)
                .frame(width: inToolbar ? 20 : 28, height: inToolbar ? 20 : 28)
                .foregroundStyle(Color.primary)
        }
        .frame(width: inToolbar ? 34 : 48, height: inToolbar ? 34 : 48)
        .accessibilityHidden(true)
    }

    private func accessibilityStatus(at date: Date) -> String {
        let completion = "\(session.completedSetCount) of \(session.sets.count) sets completed"
        guard session.isStopwatchRunning else { return completion }
        return "\(completion), rest \(session.formattedStopwatchElapsed(at: date))"
    }
}

private struct WorkoutLauncherSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background {
                Circle().fill(FormPalette.raised(for: colorScheme))
            }
            .overlay {
                Circle().strokeBorder(
                    FormPalette.hairline(for: colorScheme),
                    lineWidth: contrast == .increased ? 1.5 : 1
                )
            }
            .formShadow(elevation: .floating)
    }
}

extension View {
    func workoutLauncherGroup() -> some View {
        accessibilityElement(children: .contain)
            .accessibilityLabel("Workouts in progress")
            .accessibilityIdentifier("home.minimizedWorkouts")
    }

    @ViewBuilder
    fileprivate func workoutLauncherSurface(inToolbar: Bool) -> some View {
        if inToolbar {
            frame(width: 48, height: 48)
                .glassEffect(.regular.interactive(), in: Circle())
                .contentShape(Circle())
        } else {
            let size = MinimizedWorkoutLauncher.floatingSize
            frame(width: size, height: size)
                .modifier(WorkoutLauncherSurface())
                .contentShape(Circle())
        }
    }
}
