import ActivityKit
import SwiftUI
import WidgetKit

@main
struct FitnessTrackerWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutStopwatchLiveActivityWidget()
    }
}

struct WorkoutStopwatchLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutStopwatchAttributes.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    RestActivityHeading(isCompact: false)
                    Spacer(minLength: 8)
                    CompletedSetsLabel(count: context.state.completedSetCount, includesLogged: true)
                }

                RestActivityDetails(
                    exerciseName: context.attributes.exerciseName,
                    startedAt: context.state.stopwatchStartedAt,
                    isIsland: false
                )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background {
                LinearGradient(
                    colors: [RestActivityStyle.surfaceHighlight, RestActivityStyle.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
            .activityBackgroundTint(RestActivityStyle.surface)
            .activitySystemActionForegroundColor(RestActivityStyle.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    RestActivityHeading(isCompact: true)
                        .padding(.leading, 6)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    CompletedSetsLabel(count: context.state.completedSetCount, includesLogged: false)
                        .padding(.trailing, 6)
                }

                // The exercise gets the entire width below the camera. A timer
                // in the trailing region can otherwise squeeze its title away.
                DynamicIslandExpandedRegion(.bottom) {
                    RestActivityDetails(
                        exerciseName: context.attributes.exerciseName,
                        startedAt: context.state.stopwatchStartedAt,
                        isIsland: true
                    )
                    .padding(.horizontal, 6)
                    .padding(.top, 2)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                RestActivitySymbol(size: 16)
            } compactTrailing: {
                RestElapsedTime(
                    startedAt: context.state.stopwatchStartedAt,
                    size: 13,
                    width: 52,
                    alignment: .trailing
                )
            } minimal: {
                RestActivitySymbol(size: 18)
            }
            .keylineTint(RestActivityStyle.accent)
        }
    }
}

private enum RestActivityStyle {
    // These surfaces are always dark, including when the phone uses light
    // appearance. Explicit colors keep secondary labels legible in both modes.
    static let surface = Color(red: 19 / 255, green: 20 / 255, blue: 20 / 255)
    static let surfaceHighlight = Color(red: 32 / 255, green: 33 / 255, blue: 32 / 255)
    static let accent = Color(red: 255 / 255, green: 135 / 255, blue: 108 / 255)
    static let primaryText = Color(red: 249 / 255, green: 249 / 255, blue: 247 / 255)
    static let secondaryText = Color(red: 181 / 255, green: 184 / 255, blue: 191 / 255)
    static let success = Color(red: 115 / 255, green: 211 / 255, blue: 143 / 255)
}

private struct RestActivitySymbol: View {
    let size: CGFloat

    var body: some View {
        Image(systemName: "stopwatch.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(RestActivityStyle.accent)
            .accessibilityLabel("Rest timer")
    }
}

private struct RestActivityHeading: View {
    let isCompact: Bool

    var body: some View {
        HStack(spacing: 7) {
            RestActivitySymbol(size: 16)
                .accessibilityHidden(true)
            Text(isCompact ? "REST" : "REST TIMER")
                .font(.system(size: 11, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(RestActivityStyle.secondaryText)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rest timer")
    }
}

private struct CompletedSetsLabel: View {
    let count: Int
    let includesLogged: Bool

    private var title: String {
        let sets = count == 1 ? "1 set" : "\(count) sets"
        return includesLogged ? "\(sets) logged" : sets
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(RestActivityStyle.success)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(RestActivityStyle.secondaryText)
        }
        .font(.system(size: 12, weight: .medium))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 set logged" : "\(count) sets logged")
        .accessibilityIdentifier("liveActivity.completedSets")
    }
}

private struct RestActivityDetails: View {
    let exerciseName: String
    let startedAt: Date
    let isIsland: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(exerciseName)
                .font(.system(size: isIsland ? 20 : 22, weight: .semibold))
                .foregroundStyle(RestActivityStyle.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("liveActivity.exerciseName")

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                RestElapsedTime(
                    startedAt: startedAt,
                    size: isIsland ? 40 : 46,
                    width: isIsland ? 172 : 194
                )

                Spacer(minLength: 0)

                Text("Since last set")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(RestActivityStyle.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

private struct RestElapsedTime: View {
    let startedAt: Date
    let size: CGFloat
    let width: CGFloat
    var alignment: TextAlignment = .leading

    var body: some View {
        // Keep system-driven updates when the app is suspended. Timer Text is
        // flexible-width: bound it explicitly so it cannot consume its siblings.
        // Budget for hours from the outset so the layout survives 59:59 → 1:00:00.
        Text(timerInterval: startedAt...Date.distantFuture, countsDown: false, showsHours: true)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(RestActivityStyle.accent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(alignment)
            .frame(width: width, alignment: alignment == .trailing ? .trailing : .leading)
            .accessibilityLabel("Time since last set")
            .accessibilityValue(Text(timerInterval: startedAt...Date.distantFuture, countsDown: false, showsHours: true))
            .accessibilityIdentifier("liveActivity.elapsedTime")
    }
}

#if DEBUG
private enum RestActivityPreview {
    static let exercise = WorkoutStopwatchAttributes(exerciseName: "Shoulder Press")
    static let longExercise = WorkoutStopwatchAttributes(exerciseName: "Single Arm Dumbbell Shoulder Press")
    static let resting = WorkoutStopwatchAttributes.ContentState(
        stopwatchStartedAt: .now.addingTimeInterval(-144), completedSetCount: 3
    )
    static let firstSet = WorkoutStopwatchAttributes.ContentState(
        stopwatchStartedAt: .now, completedSetCount: 1
    )
    static let hour = WorkoutStopwatchAttributes.ContentState(
        stopwatchStartedAt: .now.addingTimeInterval(-3_661), completedSetCount: 12
    )
}

#Preview("Lock Screen", as: .content, using: RestActivityPreview.exercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.resting
    RestActivityPreview.firstSet
    RestActivityPreview.hour
}

#Preview("Expanded", as: .dynamicIsland(.expanded), using: RestActivityPreview.exercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.resting
    RestActivityPreview.hour
}

#Preview("Compact", as: .dynamicIsland(.compact), using: RestActivityPreview.exercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.resting
    RestActivityPreview.hour
}

#Preview("Minimal", as: .dynamicIsland(.minimal), using: RestActivityPreview.exercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.resting
}

#Preview("Long Exercise", as: .content, using: RestActivityPreview.longExercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.hour
}

#Preview("Long Exercise Island", as: .dynamicIsland(.expanded), using: RestActivityPreview.longExercise) {
    WorkoutStopwatchLiveActivityWidget()
} contentStates: {
    RestActivityPreview.hour
}
#endif
