import ActivityKit
import Foundation

struct WorkoutStopwatchAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var stopwatchStartedAt: Date
        var completedSetCount: Int
    }

    var exerciseName: String
    // Optional for live activities created before independent superset timers.
    var sessionID: UUID? = nil
}
