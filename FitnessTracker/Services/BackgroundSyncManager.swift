import Foundation
import BackgroundTasks

final class BackgroundSyncManager {
    static let shared = BackgroundSyncManager()
    static let taskIdentifier = "com.oz.fitness.FitnessTracker.healthkitSync"

    private static let minimumInterval: TimeInterval = 20 * 60
    @MainActor weak var exerciseService: ExerciseService?

    private init() {}

    func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.taskIdentifier, using: nil) { task in
            self.handle(task: task as? BGAppRefreshTask)
        }
    }

    @MainActor
    func schedule() {
        guard let exerciseService else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = nextEligibleDate(for: exerciseService)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func handle(task: BGAppRefreshTask?) {
        guard let task else { return }
        let sync = Task {
            let success = await performSyncIfNeeded()
            task.setTaskCompleted(success: success && !Task.isCancelled)
        }
        task.expirationHandler = { sync.cancel() }
    }

    @MainActor
    private func performSyncIfNeeded() async -> Bool {
        guard let exerciseService else { return false }
        schedule()
        let healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)

        do {
            _ = try await healthKitManager.exportLatestWorkout(from: exerciseService, minimumAge: Self.minimumInterval)
            return true
        } catch {
            return false
        }
    }

    @MainActor
    private func nextEligibleDate(for exerciseService: ExerciseService) -> Date {
        guard let latestExercise = exerciseService.exercises.first else {
            return Date().addingTimeInterval(Self.minimumInterval)
        }
        let threshold = latestExercise.date.addingTimeInterval(Self.minimumInterval)
        return max(Date(), threshold)
    }
}
