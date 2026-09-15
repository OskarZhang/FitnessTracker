import SwiftData
import Foundation
import Combine

class ExerciseService: ObservableObject {

    static private let StartOfDayWorkoutToken: String = "StartOfDay"

    
    private let modelContext: ModelContext

    private var transitions: [String: [String: Int]] = [:]
    private var transitionProbabilities: [String: [String: Double]] = [:]
    @Published var exercises: [Exercise] = []

    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema(FitnessTrackerSchemaV2.models)
        return try ModelContainer(
            for: schema,
            migrationPlan: FitnessTrackerMigrationPlan.self,
            configurations: .init()
        )
    }
    
    lazy var exerciseNamesFromCSV: [String] = {
        guard let url = Bundle.main.url(forResource: "strength_workout_names", withExtension: "csv") else {
            print("CSV file not found")
            return []
        }
        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            // Split by newlines, trim whitespace, and filter out empty lines
            var lines = content.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            lines.removeFirst() // remove column name
            return lines
        } catch {
            print("Error reading CSV: \(error)")
            return []
        }
    }()

    #if DEBUG
    init(resetData: Bool = false) {
        let container = try! Self.makeContainer()
        self.modelContext = ModelContext(container)
        applyUITestResetIfNeeded(
            resetData: resetData,
            launchArguments: ProcessInfo.processInfo.arguments
        )
        finishInitialization()
    }
    #else
    init() {
        let container = try! Self.makeContainer()
        self.modelContext = ModelContext(container)
        finishInitialization()
    }
    #endif

    private func finishInitialization() {
        exercises = fetchWorkouts()
        Task {
            await buildTransitionProbabilityMatrix(data: exercises)
        }
    }

    func groupedWorkouts(query: String = "") -> [(date: Date, exercises: [Exercise])] {
        let groupedDict = Dictionary(grouping: exercises.filter({ exercise in
            query.isEmpty || exercise.name.lowercased().contains(query)
        })) { exercise in
            Calendar.current.startOfDay(for: exercise.workoutDayReferenceDate)
        }
        // Sort the dates in descending order
        let sortedDates = groupedDict.keys.sorted(by: >)
        // Map the sorted dates to an array of tuples
        let res = sortedDates.map { date in
            (date: date, exercises: groupedDict[date]!)
        }
        return res
    }

    func groupedWorkoutSessions(query: String = "") -> [ExerciseDayGroup] {
        groupedWorkouts(query: query).map { dayGroup in
            ExerciseDayGroup(
                date: dayGroup.date,
                workouts: Self.makeWorkoutGroups(from: dayGroup.exercises)
            )
        }
    }

    private static func makeWorkoutGroups(from exercises: [Exercise]) -> [ExerciseWorkoutGroup] {
        let sortedExercises = exercises.sorted { $0.date < $1.date }
        var groups: [[Exercise]] = []

        for exercise in sortedExercises {
            guard var currentGroup = groups.popLast(),
                  let firstExercise = currentGroup.first
            else {
                groups.append([exercise])
                continue
            }

            let durationWithExercise = exercise.date.timeIntervalSince(firstExercise.effectiveStartedAt)
            if durationWithExercise <= ExerciseWorkoutGroup.maximumWorkoutDuration {
                currentGroup.append(exercise)
                groups.append(currentGroup)
            } else {
                groups.append(currentGroup)
                groups.append([exercise])
            }
        }

        return groups
            .map { ExerciseWorkoutGroup(exercises: $0.sorted { $0.date > $1.date }) }
            .sorted { $0.endDate > $1.endDate }
    }
    
    func removeExerciseBulk(idSet: Set<UUID>) {
        try? modelContext.delete(model: Exercise.self, where: #Predicate { exercise in
            idSet.contains(exercise.id)
        })
        try? modelContext.save()
        exercises = fetchWorkouts()   
    }

    /// build a Markov Chain prediction matrix with exercise data
    private func buildTransitionProbabilityMatrix(data: [Exercise]) async {
        // Group exercises by date
        let calendar = Calendar.current
        let groupedByDate = Dictionary(grouping: data) { entry in
            calendar.startOfDay(for: entry.date)
        }

        // Calculate transitions
        for (_, exercises) in groupedByDate {
            let sortedExercises = exercises.sorted { $0.date < $1.date }

            // allows us to also
            let names = [""] + sortedExercises.map { $0.name }

            for idx in 0..<(names.count - 1) {
                let pair = (names[idx], names[idx + 1])
                transitions[pair.0] = transitions[pair.0] ?? [:]
                if let value = transitions[pair.0]?[pair.1] {
                    transitions[pair.0]?[pair.1] = value + 1
                } else {
                    transitions[pair.0]?[pair.1] = 1
                }
            }
        }

        // Calculate probabilities
        for (prevEx, nextExercises) in transitions {
            let total = Double(nextExercises.values.reduce(0, +))
            transitionProbabilities[prevEx] = [:]

            for (nextEx, count) in nextExercises {
                transitionProbabilities[prevEx]?[nextEx] = Double(count) / total
            }
        }
    }

    func getExerciseSuggestions(exerciseName: String) -> [String] {
        if exerciseName.isEmpty {
            return predictNextWorkout()
        } else {
            return matchingWorkoutNames(exerciseName: exerciseName)
        }
    }

    func lastExerciseSession(matching name: String) -> Exercise? {
        return exercises.filter { $0.name.lowercased() == name.lowercased()}.first
    }

    func hasExercise(on date: Date) -> Bool {
        let calendar = Calendar.current
        let targetDayStart = calendar.startOfDay(for: date)
        let targetDayEnd = targetDayStart.advanced(by: 60 * 60 * 24)
        let descriptor = FetchDescriptor<Exercise>(
            predicate: #Predicate { exercise in
                exercise.date < targetDayEnd && exercise.date >= targetDayStart
            }
        )

        let count = (try? modelContext.fetchCount(descriptor)) ?? 0
        return count > 0
    }

    private func predictNextWorkout() -> [String] {
        var lastWorkoutName: String = ExerciseService.StartOfDayWorkoutToken
        if let mostRecentWorkout = exercises.first,
           Calendar.current.isDateInToday(mostRecentWorkout.date) {
            lastWorkoutName = mostRecentWorkout.name
        }
        
        let res = (transitionProbabilities[lastWorkoutName] ?? [:])
            .sorted { $0.value > $1.value } // sort exercises by probability
            .map { $0.key } // map to exercise name

        if res.count < 10 {
            var seenNames = Set<String>()
            return (res + exercises.filter { $0.type == .strength }.map(\.name) + exerciseNamesFromCSV)
                .filter { seenNames.insert($0.lowercased()).inserted }
        }
        return res
    }

    func addExercise(_ exercise: Exercise) {
        modelContext.insert(exercise)
        exercises.insert(exercise, at: 0)
        try? modelContext.save()
    }

    func updateExercise(_ exercise: Exercise, sets: [StrengthSet], endedAt: Date) {
        exercise.strengthSets = sets
        exercise.date = endedAt
        try? modelContext.save()
        exercises = fetchWorkouts()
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

    private func fetchWorkouts() -> [Exercise] {
        let descriptor = FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        return (try? modelContext.fetch(descriptor)) ?? []
    }

}

#if DEBUG
private extension ExerciseService {
    func applyUITestResetIfNeeded(resetData: Bool, launchArguments: [String]) {
        guard resetData else { return }

        resetAllDataForUITests()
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
        try? modelContext.save()
    }

    func resetAllDataForUITests() {
        let descriptor = FetchDescriptor<Exercise>()
        guard let existing = try? modelContext.fetch(descriptor) else { return }
        for exercise in existing {
            modelContext.delete(exercise)
        }
        try? modelContext.save()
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
        try? modelContext.save()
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
        try? modelContext.save()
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
            exercise.startedAt = startedAt
            modelContext.insert(exercise)
        }

        try? modelContext.save()
    }
}
#else
private extension ExerciseService {
    func applyUITestResetIfNeeded(resetData: Bool, launchArguments: [String]) {}
}
#endif

struct ExerciseDayGroup: Identifiable {
    let date: Date
    let workouts: [ExerciseWorkoutGroup]

    var id: Date { date }
    var exercises: [Exercise] { workouts.flatMap(\.exercises) }
}

struct ExerciseWorkoutGroup: Identifiable {
    static let maximumWorkoutDuration: TimeInterval = 3 * 60 * 60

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

extension Exercise {
    static let legacyStartedAtFallbackInterval: TimeInterval = 10 * 60

    var workoutDayReferenceDate: Date {
        startedAt ?? date
    }

    var effectiveStartedAt: Date {
        startedAt ?? date.addingTimeInterval(-Self.legacyStartedAtFallbackInterval)
    }
}
