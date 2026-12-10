import ActivityKit
import Foundation

@MainActor
final class WorkoutStopwatchLiveActivityController {
    static let shared = WorkoutStopwatchLiveActivityController()

    private var operationVersions: [UUID: Int] = [:]

    private init() {}

    #if DEBUG
    func resetForUITests() {
        // ActivityKit can outlive the test process. Capture only the activities
        // that existed at reset so later requests from this test stay intact.
        let previousActivities = Activity<WorkoutStopwatchAttributes>.activities
        Task {
            for activity in previousActivities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
    #endif

    func restartStopwatch(
        sessionID: UUID,
        exerciseName: String,
        completedSetCount: Int,
        startedAt: Date
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let version = nextOperationVersion(for: sessionID)

        let content = ActivityContent(
            state: WorkoutStopwatchAttributes.ContentState(
                stopwatchStartedAt: startedAt,
                completedSetCount: completedSetCount
            ),
            staleDate: nil
        )

        Task { @MainActor in
            guard operationVersions[sessionID] == version else { return }
            if let activity = currentActivity(for: sessionID) {
                await activity.update(content)
                return
            }

            // Old activities have no draft identity. Replace the matching
            // legacy activity once rather than keeping a duplicate rest timer.
            for activity in Activity<WorkoutStopwatchAttributes>.activities
                where activity.attributes.sessionID == nil && activity.attributes.exerciseName == exerciseName {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            guard operationVersions[sessionID] == version else { return }

            do {
                _ = try Activity.request(
                    attributes: WorkoutStopwatchAttributes(exerciseName: exerciseName, sessionID: sessionID),
                    content: content,
                    pushType: nil
                )
            } catch {
                // The in-app rest timer remains available if the system cannot
                // create another live activity.
            }
        }
    }

    func stopStopwatch(sessionID: UUID) {
        _ = nextOperationVersion(for: sessionID)
        Task { @MainActor in
            for activity in Activity<WorkoutStopwatchAttributes>.activities
                where activity.attributes.sessionID == sessionID {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func currentActivity(for sessionID: UUID) -> Activity<WorkoutStopwatchAttributes>? {
        Activity<WorkoutStopwatchAttributes>.activities.first {
            $0.attributes.sessionID == sessionID
        }
    }

    private func nextOperationVersion(for sessionID: UUID) -> Int {
        let version = (operationVersions[sessionID] ?? 0) + 1
        operationVersions[sessionID] = version
        return version
    }
}
