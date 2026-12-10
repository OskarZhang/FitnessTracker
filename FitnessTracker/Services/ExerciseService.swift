import SwiftData
import Foundation
import Combine

class ExerciseService: ObservableObject {

    private let modelContext: ModelContext
    @Published private(set) var exercises: [Exercise] = []

    lazy var exerciseNamesFromCSV: [String] = {
        guard let url = Bundle.main.url(forResource: "strength_workout_names", withExtension: "csv") else {
            print("CSV file not found")
            return []
        }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            // Split by newlines, trim whitespace, and filter out empty lines
            let lines = content.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return Array(lines.dropFirst()) // Skip the column name.
        } catch {
            print("Error reading CSV: \(error)")
            return []
        }
    }()

    convenience init(resetData: Bool = false) throws {
        let store = WorkoutStore(originalURL: ModelConfiguration().url)
        let (context, rows) = try store.open { url in
            let container = try ModelContainer(
                for: Schema(versionedSchema: FitnessTrackerSchemaV3.self),
                migrationPlan: FitnessTrackerMigrationPlan.self,
                configurations: ModelConfiguration(url: url)
            )
            let context = ModelContext(container)
            return (context, try Self.fetchWorkouts(in: context))
        }
        self.init(modelContext: context, exercises: rows)
        #if DEBUG
        if resetData {
            try applyUITestReset(launchArguments: ProcessInfo.processInfo.arguments)
            exercises = try Self.fetchWorkouts(in: context)
        }
        #endif
    }

    convenience init(modelContext: ModelContext) throws {
        self.init(modelContext: modelContext, exercises: try Self.fetchWorkouts(in: modelContext))
    }

    private init(modelContext: ModelContext, exercises: [Exercise]) {
        self.modelContext = modelContext
        self.exercises = exercises
    }

    func groupedWorkoutSessions() -> [ExerciseDayGroup] {
        let calendar = Calendar.current
        let days = Dictionary(grouping: exercises) { calendar.startOfDay(for: $0.workoutDayReferenceDate) }
        return days.map { date, rows in
            let sessions = Dictionary(grouping: rows) { $0.workoutSession?.id ?? $0.id }
            let workouts = sessions.values.map { ExerciseWorkoutGroup(exercises: $0) }
            return ExerciseDayGroup(date: date, workouts: workouts.sorted { $0.endDate > $1.endDate })
        }.sorted { $0.date > $1.date }
    }

    func removeExerciseBulk(idSet: Set<UUID>) throws {
        let deleted = exercises.filter { idSet.contains($0.id) }
        let remaining = exercises.filter { !idSet.contains($0.id) }
        try commitChanges(remaining, affectedDates: deleted.map(\.workoutDayReferenceDate), deleting: deleted)
    }

    func getExerciseSuggestions(exerciseName: String) -> [String] {
        if exerciseName.isEmpty {
            return predictNextWorkout()
        } else {
            return matchingWorkoutNames(exerciseName: exerciseName)
        }
    }

    func lastExerciseSession(matching name: String) -> Exercise? {
        exercises.first { $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func predictNextWorkout() -> [String] {
        // Count only transitions from the current exercise. A nil predecessor
        // represents the first exercise of a day, including today's first pick.
        let calendar = Calendar.current
        let latest = exercises.first
        let source = latest.flatMap { calendar.isDateInToday($0.date) ? $0.name : nil }
        var counts: [String: Int] = [:]
        var previous: Exercise?
        for exercise in exercises.reversed() {
            if let prior = previous, !calendar.isDate(prior.date, inSameDayAs: exercise.date) {
                previous = nil
            }
            if previous?.name == source {
                counts[exercise.name, default: 0] += 1
            }
            previous = exercise
        }
        let predictions = counts.sorted { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
        }.map(\.key)

        if predictions.count < 10 {
            var seenNames = Set<String>()
            return (predictions + exercises.filter { $0.type == .strength }.map(\.name) + exerciseNamesFromCSV)
                .filter { seenNames.insert($0.lowercased()).inserted }
        }
        return predictions
    }

    func addExercise(_ exercise: Exercise) throws {
        modelContext.insert(exercise)
        try commitChanges(exercises + [exercise], affectedDates: [exercise.workoutDayReferenceDate])
    }

    func updateExercise(_ exercise: Exercise, sets: [StrengthSet], endedAt: Date) throws {
        let previousDate = exercise.workoutDayReferenceDate
        exercise.strengthSets = sets
        exercise.date = endedAt
        try commitChanges(exercises, affectedDates: [previousDate, exercise.workoutDayReferenceDate])
    }

    private func commitChanges(_ updated: [Exercise], affectedDates: [Date], deleting deleted: [Exercise] = []) throws {
        let calendar = Calendar.current
        let days = Set(affectedDates.map { calendar.startOfDay(for: $0) })
        let isAffected = { (row: Exercise) in days.contains(calendar.startOfDay(for: row.workoutDayReferenceDate)) }
        let affected = updated.filter(isAffected)
        // After travel, a stored session can straddle two local days. Never split or
        // delete that session while some of its members are outside the working set.
        let sessions = Set((affected + deleted).compactMap(\.workoutSession))
        let crossesDays = sessions.contains { $0.exercises.contains { !isAffected($0) } }
        WorkoutSession.reconcile(crossesDays ? updated : affected, removing: deleted, in: modelContext)
        for exercise in deleted { modelContext.delete(exercise) }
        do {
            try modelContext.save()
            exercises = updated.sorted { $0.date > $1.date }
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private func matchingWorkoutNames(exerciseName: String) -> [String] {
        let normalizedQuery = exerciseName.lowercased()
        var seenNames = Set<String>()
        var existingMatches: [String] = []

        for exercise in exercises where exercise.name.lowercased().contains(normalizedQuery) {
            let normalizedName = exercise.name.lowercased()
            guard seenNames.insert(normalizedName).inserted else { continue }
            existingMatches.append(exercise.name)
        }

        var matches = existingMatches
        for stockName in exerciseNamesFromCSV where stockName.lowercased().contains(normalizedQuery) {
            guard seenNames.insert(stockName.lowercased()).inserted else { continue }
            matches.append(stockName)
        }

        return matches
    }

    private static func fetchWorkouts(in modelContext: ModelContext) throws -> [Exercise] {
        let descriptor = FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        return try modelContext.fetch(descriptor)
    }

}

#if DEBUG
private extension ExerciseService {
    func applyUITestReset(launchArguments: [String]) throws {
        try resetAllDataForUITests()
        SetLoggingSessionStore.clear()

        if launchArguments.contains("UI_TEST_SEED_ORDERING") {
            seedOrderingUITestData()
        }

        if launchArguments.contains("UI_TEST_SEED_EXISTING_BENCH_PRESS") {
            seedExistingBenchPressUITestData()
        }

        if launchArguments.contains("UI_TEST_SEED_WORKOUT_DURATION_GROUPS") {
            seedWorkoutDurationGroupsUITestData()
        }

        if launchArguments.contains("UI_TEST_SEED_DESIGN_AUDIT") {
            seedDesignAuditData()
        }

        WorkoutSession.reconcile(try Self.fetchWorkouts(in: modelContext), in: modelContext)
        try modelContext.save()
    }

    /// A repeatable, debug-only history for visual review and interaction tests.
    /// Only reached through an explicit UI_TEST_RESET launch on the simulator.
    func seedDesignAuditData() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let history: [(day: Int, minute: Int, name: String, weights: [Double], reps: [Int])] = [
            (0, 8 * 60 + 48, "Bench Press", [135, 155, 155, 145], [10, 8, 8, 10]),
            (0, 8 * 60 + 28, "Incline Dumbbell Press", [42.5, 45, 45], [12, 10, 10]),
            (0, 8 * 60 + 10, "Pull Up", [0, 0, 0], [8, 8, 6]),
            (-1, 18 * 60 + 35, "Romanian Deadlift", [135, 155, 175], [10, 10, 8]),
            (-1, 18 * 60 + 15, "Bulgarian Split Squat — Dumbbells", [30, 35, 35], [12, 10, 10]),
            (-1, 8 * 60 + 20, "Push Up", [0, 0, 0], [20, 18, 15]),
            (-3, 8 * 60 + 45, "Bench Press", [135, 145, 150], [10, 8, 8]),
            (-3, 8 * 60 + 20, "Cable Row", [100, 110, 110], [12, 10, 10]),
            (-5, 9 * 60 + 25, "Back Squat", [135, 185, 205, 205], [10, 8, 6, 6]),
            (-5, 9 * 60 + 5, "Standing Calf Raise", [90, 90, 90], [15, 15, 15]),
            (-7, 8 * 60 + 45, "Bench Press", [125, 135, 145], [10, 10, 8]),
            (-10, 8 * 60 + 45, "Bench Press", [115, 125, 135], [12, 10, 8]),
            (-14, 8 * 60 + 45, "Bench Press", [115, 125, 125], [10, 10, 8]),
            (-21, 8 * 60 + 45, "Bench Press", [95, 115, 115], [12, 10, 10]),
            (-28, 8 * 60 + 45, "Bench Press", [95, 105, 115], [12, 10, 8]),
        ]
        for item in history {
            let day = calendar.date(byAdding: .day, value: item.day, to: today)!
            let end = day.addingTimeInterval(TimeInterval(item.minute * 60))
            let records = zip(item.weights, item.reps).map {
                StrengthSetRecord(weightInLbs: $0.0, reps: $0.1)
            }
            let exercise = Exercise(
                date: end,
                startedAt: end.addingTimeInterval(-12 * 60),
                name: item.name,
                type: .strength,
                strengthSets: records
            )
            modelContext.insert(exercise)
        }
        let runEnd = calendar.date(byAdding: .day, value: -8, to: today)!.addingTimeInterval(8 * 3600)
        modelContext.insert(Exercise(
            date: runEnd,
            startedAt: runEnd.addingTimeInterval(-29 * 60),
            name: "Morning Run",
            type: .cardio,
            distanceInMiles: 3.2,
            durationInSeconds: 29 * 60,
            averageHeartRate: 142
        ))
    }

    func resetAllDataForUITests() throws {
        let descriptor = FetchDescriptor<Exercise>()
        let existing = try modelContext.fetch(descriptor)
        for exercise in existing {
            modelContext.delete(exercise)
        }
        for session in try modelContext.fetch(FetchDescriptor<WorkoutSession>()) {
            modelContext.delete(session)
        }
        try modelContext.save()
    }

    func seedOrderingUITestData() {
        let exercise = Exercise(
            name: "Order Check Bench",
            type: .strength,
            strengthSets: [
                StrengthSet(weightInLbs: 35, reps: 10),
                StrengthSet(weightInLbs: 40, reps: 10),
                StrengthSet(weightInLbs: 50, reps: 10),
            ]
        )
        modelContext.insert(exercise)
    }

    func seedExistingBenchPressUITestData() {
        let exercise = Exercise(
            name: "Bench Press",
            type: .strength,
            strengthSets: [
                StrengthSet(weightInLbs: 135, reps: 8),
            ]
        )
        modelContext.insert(exercise)
    }

    func seedWorkoutDurationGroupsUITestData() {
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: Date())

        let seededExercises: [(name: String, minutesFromStartOfDay: Int)] = [
            ("Bench Press", 9 * 60),
            ("Incline Press", 9 * 60 + 10),
            ("Cable Fly", 9 * 60 + 25),
            ("Lat Pulldown", 9 * 60 + 41),
            ("Evening Row", 13 * 60),
        ]

        for seed in seededExercises {
            let date = dayStart.addingTimeInterval(TimeInterval(seed.minutesFromStartOfDay * 60))
            let startedAt = date.addingTimeInterval(-Exercise.legacyStartedAtFallbackInterval)
            let exercise = Exercise(
                date: date,
                startedAt: startedAt,
                name: seed.name,
                type: .strength,
                strengthSets: [
                    StrengthSetRecord(weightInLbs: 100, reps: 10),
                ]
            )
            modelContext.insert(exercise)
        }
    }
}
#endif

struct ExerciseDayGroup: Identifiable {
    let date: Date
    let workouts: [ExerciseWorkoutGroup]

    var id: Date { date }
}

struct ExerciseWorkoutGroup: Identifiable {
    let exercises: [Exercise]

    var id: String {
        exercises.map { $0.id.uuidString }.joined(separator: "-")
    }

    var startDate: Date {
        exercises.map(\.effectiveStartedAt).min() ?? .now
    }

    var endDate: Date {
        exercises.map(\.date).max() ?? startDate
    }

    var duration: TimeInterval {
        max(0, endDate.timeIntervalSince(startDate))
    }
}
