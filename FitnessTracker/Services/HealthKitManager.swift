import Foundation
import HealthKit

@MainActor
final class HealthKitWorkoutExporter {
    enum Result {
        case exported, alreadyExported, noWorkout, tooRecent, inProgress
    }

    private let defaults: UserDefaults
    private let exportedIDsKey = "healthKitExportedExerciseIDs"
    private var isExporting = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func exportLatest(
        from days: [ExerciseDayGroup],
        minimumAge: TimeInterval = 0,
        now: Date = .now,
        write: (ExerciseWorkoutGroup) async throws -> Void
    ) async throws -> Result {
        guard !isExporting else { return .inProgress }
        let strengthSessions = days.lazy.flatMap(\.workouts).compactMap { session -> ExerciseWorkoutGroup? in
            let exercises = session.exercises.filter { $0.type == .strength }
            return exercises.isEmpty ? nil : ExerciseWorkoutGroup(exercises: exercises)
        }
        guard let latest = strengthSessions.max(by: { $0.endDate < $1.endDate }) else { return .noWorkout }
        guard now.timeIntervalSince(latest.endDate) >= minimumAge else { return .tooRecent }

        // Older versions recorded only a cutoff. Keep it fixed and track new
        // exports by exercise so a session can grow without replaying old sets.
        let legacyCutoff = defaults.object(forKey: "healthKitLastExportedDate") as? Date ?? .distantPast
        var exportedIDs = Set(defaults.stringArray(forKey: exportedIDsKey) ?? [])
        let pending = latest.exercises.filter { $0.date > legacyCutoff && !exportedIDs.contains($0.id.uuidString) }
        guard !pending.isEmpty else { return .alreadyExported }

        isExporting = true
        defer { isExporting = false }
        let pendingIDs = pending.map { $0.id.uuidString }
        try Task.checkCancellation()
        try await write(ExerciseWorkoutGroup(exercises: pending))
        exportedIDs.formUnion(pendingIDs)
        defaults.set(Array(exportedIDs), forKey: exportedIDsKey)
        return .exported
    }
}

@MainActor
final class HealthKitManager: ObservableObject {
    private let healthStore = HKHealthStore()
    private let exporter = HealthKitWorkoutExporter()

    private let workoutType = HKObjectType.workoutType()
    private let activeEnergyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)!
    private let bodyMassType = HKObjectType.quantityType(forIdentifier: .bodyMass)!

    let typesToShare: Set<HKSampleType>
    let typesToRead: Set<HKObjectType>

    init() {
        typesToShare = [workoutType, activeEnergyType]
        typesToRead = [bodyMassType]
    }

    @Published var isAvailable: Bool = HKHealthStore.isHealthDataAvailable()
    @Published var workoutAuthorizationStatus: HKAuthorizationStatus = .notDetermined

    func refreshAuthorizationStatus() {
        guard isAvailable else { return }
        workoutAuthorizationStatus = healthStore.authorizationStatus(for: workoutType)
        debugPrint("authorized status: \(workoutAuthorizationStatus)")
    }

    func requestAuthorization() async throws {
        guard isAvailable else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            healthStore.requestAuthorization(toShare: typesToShare, read: typesToRead) { success, error in
                if let error {
                    debugPrint("error \(error)")
                    continuation.resume(throwing: error)
                    return
                }
                if !success {
                    continuation.resume(throwing: NSError(domain: "HealthKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "HealthKit authorization failed"]))
                    return
                }
                continuation.resume(returning: ())
            }
        }
        refreshAuthorizationStatus()
    }

    func exportLatestWorkout(
        from exerciseService: ExerciseService,
        minimumAge: TimeInterval = 0
    ) async throws -> HealthKitWorkoutExporter.Result {
        guard isAvailable else { throw HKError(.errorHealthDataUnavailable) }
        refreshAuthorizationStatus()
        guard workoutAuthorizationStatus == .sharingAuthorized else { throw HKError(.errorAuthorizationDenied) }
        return try await exporter.exportLatest(
            from: exerciseService.groupedWorkoutSessions(),
            minimumAge: minimumAge,
            write: writeStrengthWorkout
        )
    }

    private func writeStrengthWorkout(_ session: ExerciseWorkoutGroup) async throws {
        let startDate = session.startDate
        let endDate = session.endDate
        guard startDate < endDate else { throw HKError(.errorInvalidArgument) }
        let totalSets = session.exercises.reduce(0) { $0 + $1.orderedStrengthSets.count }
        // Stable identifiers also cover retries after HealthKit saved a sample
        // but before the app recorded the successful export.
        let syncID = session.exercises.map { $0.id.uuidString }.sorted().joined(separator: "-")
        let bodyWeightInLbs = try await fetchMostRecentBodyMassInPounds()
        try Task.checkCancellation()
        let calories = estimateCalories(
            totalSets: totalSets,
            bodyWeightInLbs: bodyWeightInLbs,
            durationMinutes: endDate.timeIntervalSince(startDate) / 60
        )

        let config = HKWorkoutConfiguration()
        config.activityType = .functionalStrengthTraining
        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: config, device: nil)
        let sample = HKCumulativeQuantitySample(
            type: activeEnergyType,
            quantity: HKQuantity(unit: .kilocalorie(), doubleValue: calories),
            start: startDate,
            end: endDate,
            metadata: [HKMetadataKeySyncIdentifier: "energy-\(syncID)", HKMetadataKeySyncVersion: 1]
        )
        try await builder.beginCollection(at: startDate)
        try await builder.addMetadata([HKMetadataKeySyncIdentifier: "workout-\(syncID)", HKMetadataKeySyncVersion: 1])
        try await builder.addSamples([sample])
        try await builder.endCollection(at: endDate)
        // Finishing saves the workout, even if a locked device returns nil.
        _ = try await builder.finishWorkout()
    }

    func mostRecentBodyMassInPounds() async -> Double? {
        do {
            return try await fetchMostRecentBodyMassInPounds()
        } catch {
            return nil
        }
    }

    private func estimateCalories(totalSets: Int, bodyWeightInLbs: Double?, durationMinutes: Double) -> Double {
        let weightKg = (bodyWeightInLbs ?? 155.0) * 0.45359237
        let hours = durationMinutes / 60.0
        let met = 3.5
        let setFactor = max(1.0, Double(totalSets) / 10.0)
        let calories = met * weightKg * hours * setFactor
        return max(1.0, calories)
    }

    private func fetchMostRecentBodyMassInPounds() async throws -> Double? {
        guard isAvailable else { return nil }
        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: bodyMassType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sortDescriptor]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let sample = samples?.first as? HKQuantitySample
                let pounds = sample?.quantity.doubleValue(for: .pound())
                continuation.resume(returning: pounds)
            }
            healthStore.execute(query)
        }
    }
}
