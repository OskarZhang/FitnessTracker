//
//  Data.swift
//  FitnessTracker
//
//  Created by Oskar Zhang on 9/2/24.
//

import SwiftData
import SwiftUI

enum ExerciseType: String, Codable {
    case strength
    case cardio
}

struct StrengthSetRecord: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var weightInLbs: Double
    var reps: Int
    var restSeconds: Int?
    var rpe: Int?

    init(
        id: UUID = UUID(),
        weightInLbs: Double,
        reps: Int,
        restSeconds: Int? = nil,
        rpe: Int? = nil
    ) {
        self.id = id
        self.weightInLbs = weightInLbs
        self.reps = reps
        self.restSeconds = restSeconds
        self.rpe = rpe
    }
}

enum FitnessTrackerSchemaV0: VersionedSchema {
    static var versionIdentifier: Schema.Version = .init(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Exercise.self, StrengthSet.self]
    }

    @Model
    final class Exercise {
        @Attribute(.unique) var id: UUID = UUID()
        var type: ExerciseType
        var name: String
        var date: Date
        var notes: String?

        @Relationship(deleteRule: .cascade) var sets: [StrengthSet]?

        var distanceInMiles: Double?
        var durationInSeconds: Int?
        var averageHeartRate: Int?

        init(
            date: Date = .now,
            notes: String? = nil,
            name: String,
            type: ExerciseType,
            sets: [StrengthSet]? = nil,
            distanceInMiles: Double? = nil,
            durationInSeconds: Int? = nil,
            averageHeartRate: Int? = nil
        ) {
            self.date = date
            self.notes = notes
            self.name = name
            self.type = type
            self.sets = sets
            self.distanceInMiles = distanceInMiles
            self.durationInSeconds = durationInSeconds
            self.averageHeartRate = averageHeartRate
        }
    }

    @Model
    final class StrengthSet {
        var weightInLbs: Double
        var reps: Int
        var restSeconds: Int?
        var rpe: Int?

        init(weightInLbs: Double, reps: Int, restSeconds: Int? = nil, rpe: Int? = nil) {
            self.weightInLbs = weightInLbs
            self.reps = reps
            self.restSeconds = restSeconds
            self.rpe = rpe
        }
    }
}

enum FitnessTrackerSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version = .init(2, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Exercise.self, StrengthSet.self]
    }

    @Model
    final class Exercise {
        @Attribute(.unique) var id: UUID = UUID()
        var type: ExerciseType
        var name: String
        var date: Date
        var notes: String?

        // Legacy relationship retained for migration + fallback backfill.
        @Relationship(deleteRule: .cascade) var sets: [StrengthSet]?

        var strengthSets: [StrengthSetRecord] = []

        var distanceInMiles: Double?
        var durationInSeconds: Int?
        var averageHeartRate: Int?

        init(
            date: Date = .now,
            notes: String? = nil,
            name: String,
            type: ExerciseType,
            sets: [StrengthSet]? = nil,
            strengthSets: [StrengthSetRecord] = [],
            distanceInMiles: Double? = nil,
            durationInSeconds: Int? = nil,
            averageHeartRate: Int? = nil
        ) {
            self.date = date
            self.notes = notes
            self.name = name
            self.type = type
            self.sets = sets
            self.strengthSets = strengthSets
            self.distanceInMiles = distanceInMiles
            self.durationInSeconds = durationInSeconds
            self.averageHeartRate = averageHeartRate
        }
    }

    @Model
    final class StrengthSet {
        var weightInLbs: Double
        var reps: Int
        var restSeconds: Int?
        var rpe: Int?

        init(weightInLbs: Double, reps: Int, restSeconds: Int? = nil, rpe: Int? = nil) {
            self.weightInLbs = weightInLbs
            self.reps = reps
            self.restSeconds = restSeconds
            self.rpe = rpe
        }
    }
}

enum FitnessTrackerSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version = .init(3, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Exercise.self, StrengthSet.self]
    }

    @Model
    final class Exercise {
        @Attribute(.unique) var id: UUID = UUID()
        var type: ExerciseType
        var name: String
        var date: Date
        var startedAt: Date?
        var notes: String?

        // Legacy relationship retained for migration + fallback backfill.
        @Relationship(deleteRule: .cascade) var sets: [StrengthSet]?

        var strengthSets: [StrengthSetRecord] = []

        var distanceInMiles: Double?
        var durationInSeconds: Int?
        var averageHeartRate: Int?

        init(
            date: Date = .now,
            startedAt: Date? = nil,
            notes: String? = nil,
            name: String,
            type: ExerciseType,
            sets: [StrengthSet]? = nil,
            strengthSets: [StrengthSetRecord] = [],
            distanceInMiles: Double? = nil,
            durationInSeconds: Int? = nil,
            averageHeartRate: Int? = nil
        ) {
            self.date = date
            self.startedAt = startedAt
            self.notes = notes
            self.name = name
            self.type = type
            self.sets = sets
            self.strengthSets = strengthSets
            self.distanceInMiles = distanceInMiles
            self.durationInSeconds = durationInSeconds
            self.averageHeartRate = averageHeartRate
        }
    }

    @Model
    final class StrengthSet {
        var weightInLbs: Double
        var reps: Int
        var restSeconds: Int?
        var rpe: Int?

        init(weightInLbs: Double, reps: Int, restSeconds: Int? = nil, rpe: Int? = nil) {
            self.weightInLbs = weightInLbs
            self.reps = reps
            self.restSeconds = restSeconds
            self.rpe = rpe
        }
    }
}

enum FitnessTrackerSchemaV3: VersionedSchema {
    static var versionIdentifier: Schema.Version = .init(4, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Exercise.self, StrengthSet.self, WorkoutSession.self]
    }

    @Model
    final class WorkoutSession {
        @Attribute(.unique) var id: UUID = UUID()
        var startedAt: Date
        var endedAt: Date
        @Relationship(inverse: \Exercise.workoutSession) var exercises: [Exercise] = []

        init(startedAt: Date, endedAt: Date) {
            self.startedAt = startedAt
            self.endedAt = endedAt
        }
    }

    @Model
    final class Exercise {
        @Attribute(.unique) var id: UUID = UUID()
        var type: ExerciseType
        var name: String
        var date: Date
        var startedAt: Date?
        var notes: String?
        var workoutSession: WorkoutSession?
        // Whole idle seconds before this exercise started, when known.
        var restBeforeSeconds: Int?

        // Legacy relationship retained for migration + fallback backfill.
        @Relationship(deleteRule: .cascade) var sets: [StrengthSet]?

        var strengthSets: [StrengthSetRecord] = []

        var distanceInMiles: Double?
        var durationInSeconds: Int?
        var averageHeartRate: Int?

        init(
            date: Date = .now,
            startedAt: Date? = nil,
            notes: String? = nil,
            name: String,
            type: ExerciseType,
            sets: [StrengthSet]? = nil,
            strengthSets: [StrengthSetRecord] = [],
            distanceInMiles: Double? = nil,
            durationInSeconds: Int? = nil,
            averageHeartRate: Int? = nil
        ) {
            self.date = date
            self.startedAt = startedAt
            self.notes = notes
            self.name = name
            self.type = type
            self.sets = sets
            self.strengthSets = strengthSets
            self.distanceInMiles = distanceInMiles
            self.durationInSeconds = durationInSeconds
            self.averageHeartRate = averageHeartRate
        }
    }

    @Model
    final class StrengthSet {
        var weightInLbs: Double
        var reps: Int
        var restSeconds: Int?
        var rpe: Int?

        init(weightInLbs: Double, reps: Int, restSeconds: Int? = nil, rpe: Int? = nil) {
            self.weightInLbs = weightInLbs
            self.reps = reps
            self.restSeconds = restSeconds
            self.rpe = rpe
        }
    }
}

enum FitnessTrackerMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [FitnessTrackerSchemaV0.self, FitnessTrackerSchemaV1.self, FitnessTrackerSchemaV2.self, FitnessTrackerSchemaV3.self]
    }

    static var stages: [MigrationStage] {
        [migrateV0toV1, migrateV1toV2, migrateV2toV3]
    }

    static let migrateV0toV1 = MigrationStage.custom(
        fromVersion: FitnessTrackerSchemaV0.self,
        toVersion: FitnessTrackerSchemaV1.self,
        willMigrate: nil,
        didMigrate: { context in
            let descriptor = FetchDescriptor<FitnessTrackerSchemaV1.Exercise>()
            let exercises = try context.fetch(descriptor)

            for exercise in exercises where exercise.strengthSets.isEmpty {
                let legacySets = exercise.sets ?? []
                guard !legacySets.isEmpty else { continue }

                exercise.strengthSets = legacySets.map { set in
                    StrengthSetRecord(
                        weightInLbs: set.weightInLbs,
                        reps: set.reps,
                        restSeconds: set.restSeconds,
                        rpe: set.rpe
                    )
                }
            }

            try context.save()
        }
    )

    static let migrateV1toV2 = MigrationStage.lightweight(
        fromVersion: FitnessTrackerSchemaV1.self,
        toVersion: FitnessTrackerSchemaV2.self
    )

    static let migrateV2toV3 = MigrationStage.custom(
        fromVersion: FitnessTrackerSchemaV2.self,
        toVersion: FitnessTrackerSchemaV3.self,
        willMigrate: nil,
        didMigrate: { context in
            let exercises = try context.fetch(FetchDescriptor<FitnessTrackerSchemaV3.Exercise>())
            FitnessTrackerSchemaV3.WorkoutSession.reconcile(exercises, in: context)
            try context.save()
        }
    )
}

typealias Exercise = FitnessTrackerSchemaV3.Exercise
typealias WorkoutSession = FitnessTrackerSchemaV3.WorkoutSession
typealias StrengthSet = StrengthSetRecord

extension Exercise {
    var orderedStrengthSets: [StrengthSetRecord] {
        strengthSets
    }

    var maxWeight: Double {
        orderedStrengthSets.map { $0.weightInLbs }.max() ?? 0.0
    }

    var maxRep: Int {
        orderedStrengthSets.map { $0.reps }.max() ?? 0
    }

    static let legacyStartedAtFallbackInterval: TimeInterval = 10 * 60

    var workoutDayReferenceDate: Date {
        startedAt ?? date
    }

    var effectiveStartedAt: Date {
        startedAt ?? date.addingTimeInterval(-Self.legacyStartedAtFallbackInterval)
    }
}

extension WorkoutSession {
    // Use the same day and three-hour window as the original history and HealthKit grouping.
    static let maximumDuration: TimeInterval = 3 * 60 * 60

    static func reconcile(_ exercises: [Exercise], removing deleted: [Exercise] = [], in context: ModelContext) {
        let calendar = Calendar.current
        let days = Dictionary(grouping: exercises) { calendar.startOfDay(for: $0.workoutDayReferenceDate) }
        var unused = Set((exercises + deleted).compactMap(\.workoutSession))

        for day in days.keys.sorted() {
            let ordered = days[day, default: []].sorted {
                $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date
            }
            var remaining = ordered[...]
            while let first = remaining.first {
                let limit = first.effectiveStartedAt.addingTimeInterval(maximumDuration)
                // The first exercise always belongs, even when it alone exceeds three hours.
                let end = remaining.dropFirst().firstIndex { $0.date > limit } ?? remaining.endIndex
                let members = remaining[..<end]
                remaining = remaining[end...]

                let endDate = members.last?.date ?? first.date
                // Keep the user's original timestamps when an end-time edit predates the start.
                let startDate = min(endDate, members.map(\.effectiveStartedAt).min() ?? endDate)
                let session: WorkoutSession
                if let existing = members.lazy.compactMap(\.workoutSession).first(where: { unused.contains($0) }) {
                    unused.remove(existing)
                    session = existing
                    session.startedAt = startDate
                    session.endedAt = endDate
                } else {
                    session = WorkoutSession(startedAt: startDate, endedAt: endDate)
                    context.insert(session)
                }

                // A parked exercise can finish after another one that started later.
                // Stable sorting keeps the end-time and ID tie-breakers from above.
                let timeline = members.sorted {
                    min($0.startedAt ?? $0.date, $0.date) < min($1.startedAt ?? $1.date, $1.date)
                }
                var latestEnd: Date?
                for exercise in timeline {
                    if exercise.workoutSession !== session { exercise.workoutSession = session }
                    if let latestEnd, let start = exercise.startedAt, start <= exercise.date {
                        exercise.restBeforeSeconds = max(0, Int(start.timeIntervalSince(latestEnd)))
                    } else {
                        exercise.restBeforeSeconds = nil
                    }
                    latestEnd = max(latestEnd ?? exercise.date, exercise.date)
                }
            }
        }

        for session in unused { context.delete(session) }
    }
}
