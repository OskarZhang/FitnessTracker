import FoundationModels
import SwiftData
import UIKit
import XCTest
@testable import FitnessTracker

@MainActor
final class WorkoutRegressionTests: XCTestCase {
    private enum Failure: Error { case write }

    private final class StubService: ExerciseServing, HealthKitManaging {
        var failWrites = false
        var saved: [Exercise] = []

        func addExercise(_ exercise: Exercise) throws {
            if failWrites { throw Failure.write }
            saved.append(exercise)
        }

        func updateExercise(_ exercise: Exercise, sets: [StrengthSet], endedAt: Date) throws {
            if failWrites { throw Failure.write }
            exercise.strengthSets = sets
            exercise.date = endedAt
        }

        func getExerciseSuggestions(exerciseName: String) -> [String] { [] }
        func lastExerciseSession(matching name: String) -> Exercise? { nil }
        func mostRecentBodyMassInPounds() async -> Double? { nil }
    }

    // The hosted tests share the app's defaults. Restore any pre-existing drafts afterwards.
    private func isolateDrafts() {
        let keys = ["pendingSetLoggingSession", "minimizedSetLoggingSessions",
                    "pendingSetLoggingSession.restoreOnNextLaunch", "pendingSetLoggingSession.restoreOwnerSessionID"]
        let stored = keys.map { ($0, UserDefaults.standard.object(forKey: $0)) }
        addTeardownBlock {
            for (key, value) in stored { UserDefaults.standard.set(value, forKey: key) }
        }
        SetLoggingSessionStore.clear()
    }

    func testSetRestSurvivesMinimizationKeypadAndSaveRetry() async throws {
        isolateDrafts()
        let service = StubService()
        let start = Date.now.addingTimeInterval(-180)
        let logger = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: nil),
                                         exerciseService: service, healthKitManager: service)
        logger.sets = (0..<3).map { _ in StrengthSetData(weightInLbs: 35, reps: 8) }
        logger.toggleSetCompletion(setIndex: 0, at: start)
        logger.minimize()
        let draft = try XCTUnwrap(SetLoggingSessionStore.loadMinimized().first)
        XCTAssertEqual(draft.sets[0].completedAt, start)
        let resumed = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: draft),
                                          exerciseService: service, healthKitManager: service, initiallyMinimized: true)
        resumed.resume()
        resumed.setFocus(setIndex: 1, type: .rep)
        resumed.onNumberPadReturn(at: start.addingTimeInterval(45.5))
        resumed.setFocus(setIndex: 1, type: .rep)
        resumed.onNumberPadReturn(at: start.addingTimeInterval(60))
        resumed.toggleSetCompletion(setIndex: 2, at: start.addingTimeInterval(120.5))
        service.failWrites = true
        XCTAssertFalse(resumed.saveWorkout())
        XCTAssertEqual(SetLoggingSessionStore.load()?.sets.map(\.restSeconds), [nil, 45, 75])
        service.failWrites = false
        XCTAssertTrue(resumed.saveWorkout())
        XCTAssertEqual(service.saved.first?.strengthSets.map(\.restSeconds), [nil, 45, 75])
    }

    func testSetRestUsesCompletionOrderAndRepairsUndoneOrDeletedIntervals() async throws {
        isolateDrafts()
        let service = StubService()
        let start = Date.now.addingTimeInterval(-180)
        let logger = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: nil),
                                         exerciseService: service, healthKitManager: service)
        logger.sets = (0..<3).map { _ in StrengthSetData(weightInLbs: 35, reps: 8) }
        logger.toggleSetCompletion(setIndex: 2, at: start)
        logger.toggleSetCompletion(setIndex: 0, at: start.addingTimeInterval(30))
        logger.toggleSetCompletion(setIndex: 1, at: start.addingTimeInterval(70))
        XCTAssertEqual(logger.sets.map(\.restSeconds), [30, 40, nil])
        logger.toggleSetCompletion(setIndex: 0)
        XCTAssertEqual(logger.sets.map(\.restSeconds), [nil, 70, nil])
        logger.deleteSet(at: IndexSet(integer: 2))
        XCTAssertNil(logger.sets[1].restSeconds)
        logger.setFocus(setIndex: 1, type: .rep)
        logger.numberPadValueBinding?.wrappedValue = 0
        XCTAssertNil(logger.stopwatchStartedAt)
        logger.toggleSetCompletion(setIndex: 0, at: start.addingTimeInterval(150))
        XCTAssertTrue(logger.saveWorkout())
        XCTAssertEqual(service.saved.first?.strengthSets.map(\.restSeconds), [nil])
    }

    func testFailedAddKeepsDraftAndStopwatchUntilSuccessfulRetry() async throws {
        isolateDrafts()
        let service = StubService()
        service.failWrites = true
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let set = StrengthSetData(weightInLbs: 42.5, reps: 8, isCompleted: true)
        let draft = PendingSetLoggingSession(exerciseName: "Row", sets: [set], stopwatchStartedAt: start, isNewExercise: true)
        let logger = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: draft),
                                         exerciseService: service, healthKitManager: service)
        logger.addSet()
        XCTAssertFalse(logger.saveWorkout())
        XCTAssertTrue(logger.canResume)
        XCTAssertEqual(logger.stopwatchStartedAt, start)
        XCTAssertEqual(SetLoggingSessionStore.load()?.sets.first?.id, set.id)
        XCTAssertTrue(service.saved.isEmpty)

        service.failWrites = false
        XCTAssertTrue(logger.saveWorkout())
        XCTAssertFalse(logger.saveWorkout())
        XCTAssertEqual(service.saved.count, 1)
        XCTAssertEqual(service.saved.first?.orderedStrengthSets.map(\.id), [set.id])
        XCTAssertNil(SetLoggingSessionStore.load())
        XCTAssertFalse(logger.canResume)
    }

    func testDateOnlyEditPreservesSetIdentityRestAndRPE() async throws {
        let service = StubService()
        let set = StrengthSet(weightInLbs: 67.5, reps: 7, restSeconds: 45, rpe: 8)
        let exercise = Exercise(name: "Row", type: .strength, strengthSets: [set])
        let logger = SetLoggingViewModel(mode: .edit(exercise: exercise), exerciseService: service, healthKitManager: service)
        logger.workoutEndedAt = exercise.date.addingTimeInterval(-60)
        service.failWrites = true
        XCTAssertFalse(logger.saveWorkout())
        service.failWrites = false
        XCTAssertTrue(logger.saveWorkout())
        XCTAssertEqual(exercise.date, logger.workoutEndedAt)
        XCTAssertEqual(exercise.orderedStrengthSets, [set])
    }

    func testLateReplacementPreservesManualSetInMinimizedDraft() async throws {
        isolateDrafts()
        let service = StubService()
        let logger = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: nil),
                                         exerciseService: service, healthKitManager: service) { _, _ in
            SetRecommendation(warmupWeight: 25, warmupReps: 10, terminalWeight: 50, terminalReps: 8, setCount: 3)
        }
        let request = try XCTUnwrap(logger.generateWeightAndSetSuggestion(insertionMode: .replace))
        let manual = StrengthSetData(weightInLbs: 35, reps: 12, isCompleted: true)
        logger.sets.append(manual)
        logger.minimize()
        await request.value
        XCTAssertFalse(logger.isGeneratingRecommendations)
        XCTAssertEqual(logger.sets.map(\.id), [manual.id])
        XCTAssertEqual(SetLoggingSessionStore.loadMinimized().first?.sets.map(\.id), [manual.id])
        XCTAssertNil(SetLoggingSessionStore.load())
    }

    func testLegacyDraftKeepsSetMetadataAndOnlyRestoresOnce() async throws {
        isolateDrafts()
        let setID = UUID()
        let legacy = """
        {
          "exerciseName":"Row", "isNewExercise":true, "showNewExerciseOnboarding":false,
          "sets":[{"id":"\(setID)", "weightInLbs":30.5, "reps":8, "restSeconds":60, "rpe":7, "isCompleted":true}]
        }
        """
        UserDefaults.standard.set(Data(legacy.utf8), forKey: "pendingSetLoggingSession")
        UserDefaults.standard.set(true, forKey: "pendingSetLoggingSession.restoreOnNextLaunch")
        let service = StubService()
        let flow = AddWorkoutViewModel(exerciseService: service, healthKitManager: service)
        let logger = try XCTUnwrap(flow.setLoggingViewModel)
        XCTAssertEqual(SetLoggingSessionStore.load()?.id, logger.sessionID)
        XCTAssertFalse(SetLoggingSessionStore.shouldRestoreOnNextLaunch)
        XCTAssertTrue(logger.saveWorkout())
        let expected = StrengthSet(id: setID, weightInLbs: 30.5, reps: 8, restSeconds: 60, rpe: 7)
        XCTAssertEqual(service.saved.first?.orderedStrengthSets, [expected])
    }

    func testLoadingParkedLoggerDoesNotWriteToEitherStore() async throws {
        isolateDrafts()
        let service = StubService()
        let parked = PendingSetLoggingSession(exerciseName: "Row", sets: [], isNewExercise: true)
        let active = PendingSetLoggingSession(exerciseName: "Press", sets: [], isNewExercise: true)
        SetLoggingSessionStore.save(active)
        SetLoggingSessionStore.saveMinimized(parked)
        let logger = SetLoggingViewModel(mode: .add(exerciseName: "Row", pendingSession: parked),
                                         exerciseService: service, healthKitManager: service, initiallyMinimized: true)
        XCTAssertTrue(logger.isMinimized)
        XCTAssertEqual(SetLoggingSessionStore.load()?.id, active.id)
        let stored = try XCTUnwrap(SetLoggingSessionStore.loadMinimized().first)
        XCTAssertEqual(stored.id, parked.id)
        XCTAssertNil(stored.startedAt)
    }

    func testPredictionsUseDayOpenersAndReflectHistoryChanges() async throws {
        let schema = Schema(versionedSchema: FitnessTrackerSchemaV3.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let service = try ExerciseService(modelContext: ModelContext(container))
        let yesterday = Calendar.current.startOfDay(for: Date()).addingTimeInterval(-3600)
        let opener = Exercise(date: yesterday, name: "Opener", type: .strength)
        let closer = Exercise(date: yesterday.addingTimeInterval(600), name: "Closer", type: .strength)
        try service.addExercise(opener)
        try service.addExercise(closer)
        XCTAssertEqual(service.getExerciseSuggestions(exerciseName: "").first, "Opener")
        let today = Exercise(name: "Opener", type: .strength)
        try service.addExercise(today)
        XCTAssertEqual(service.getExerciseSuggestions(exerciseName: "").first, "Closer")
        try service.removeExerciseBulk(idSet: [closer.id])
        XCTAssertEqual(service.getExerciseSuggestions(exerciseName: "").first, "Opener")
    }

    func testHealthExportRetriesThenDeduplicatesAcrossLaunchesAndSessionGrowth() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let exporter = HealthKitWorkoutExporter(defaults: defaults)
        let end = Date(timeIntervalSinceReferenceDate: 5000)
        let row = Exercise(date: end, startedAt: end.addingTimeInterval(-600), name: "Row", type: .strength)
        let run = Exercise(date: end, name: "Run", type: .cardio)
        let days = [ExerciseDayGroup(date: end, workouts: [ExerciseWorkoutGroup(exercises: [row, run])])]
        let tooSoon = try await exporter.exportLatest(from: days, minimumAge: 1200, now: end) { _ in XCTFail() }
        XCTAssertEqual(tooSoon, .tooRecent)
        do {
            _ = try await exporter.exportLatest(from: days) { _ in throw Failure.write }
            XCTFail("A failed write should be retryable")
        } catch Failure.write {}
        let result = try await exporter.exportLatest(from: days) { group in
            XCTAssertEqual(group.exercises.map(\.id), [row.id])
            XCTAssertEqual(group.duration, 600)
            let nested = try await exporter.exportLatest(from: days) { _ in XCTFail() }
            XCTAssertEqual(nested, .inProgress)
        }
        XCTAssertEqual(result, .exported)
        let nextLaunch = HealthKitWorkoutExporter(defaults: defaults)
        let duplicate = try await nextLaunch.exportLatest(from: days, minimumAge: 1200) { _ in XCTFail() }
        XCTAssertEqual(duplicate, .alreadyExported)
        let press = Exercise(date: end.addingTimeInterval(60), name: "Press", type: .strength)
        let updated = ExerciseWorkoutGroup(exercises: [press, row])
        let added = try await nextLaunch.exportLatest(from: [ExerciseDayGroup(date: end, workouts: [updated])]) {
            XCTAssertEqual($0.exercises.map(\.id), [press.id])
        }
        XCTAssertEqual(added, .exported)
    }

    func testPlateStackPreservesFractionsAndIgnoresRepeatedMutations() async {
        var stack = WeightPlateStack(pounds: 132.75)
        let plate = PlacedWeightPlate(cents: 500)
        XCTAssertTrue(stack.apply(.addition(plate)))
        XCTAssertFalse(stack.apply(.addition(plate)))
        XCTAssertEqual(stack.pounds, 137.75)
        XCTAssertTrue(stack.apply(.removal(id: plate.id)))
        XCTAssertFalse(stack.apply(.removal(id: plate.id)))
        XCTAssertEqual(stack.pounds, 132.75)
    }
}

@MainActor
final class ExerciseIconResolverTests: XCTestCase {
    private func isolatedDefaults() throws -> UserDefaults {
        let suite = "ExerciseIconTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return defaults
    }

    func testRealLocalModelSelectsAndStoresEquipmentWhenAvailable() async throws {
        guard SystemLanguageModel.default.isAvailable else {
            throw XCTSkip("Local model unavailable: \(SystemLanguageModel.default.availability)")
        }
        let defaults = try isolatedDefaults()
        let resolver = ExerciseIconResolver(defaults: defaults, predict: LocalExerciseIconModel.predict)
        let name = "Kettlebell Swing"
        await resolver.resolve(name)
        XCTAssertEqual(defaults.string(forKey: ExerciseIconKeys(name).automatic), "kettlebell")
    }

    func testOneRequestPerNameAcrossRowsAndRelaunch() async throws {
        let defaults = try isolatedDefaults()
        var requests = 0
        let resolver = ExerciseIconResolver(defaults: defaults) { name in
            requests += 1
            await Task.yield()
            return .rings
        }
        async let first: Void = resolver.resolve("My flyes")
        async let second: Void = resolver.resolve(" MY FLYES ")
        _ = await (first, second)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(defaults.string(forKey: ExerciseIconKeys("my flyes").automatic), "rings")
        let nextLaunch = ExerciseIconResolver(defaults: defaults) { _ in
            XCTFail("A cached choice should skip inference")
            return nil
        }
        await nextLaunch.resolve("My Flyes")
    }

    func testUnavailableAndFailedRequestsCanRetry() async throws {
        let defaults = try isolatedDefaults()
        let name = "Custom carry"
        let keys = ExerciseIconKeys(name)
        var requests = 0
        let resolver = ExerciseIconResolver(defaults: defaults) { _ in
            requests += 1
            if requests == 1 { return nil }
            if requests == 2 { throw CancellationError() }
            return .dumbbell
        }
        await resolver.resolve(name)
        await resolver.resolve(name)
        XCTAssertNil(defaults.string(forKey: keys.automatic))
        await resolver.resolve(name)
        XCTAssertEqual(defaults.string(forKey: keys.automatic), "dumbbell")
    }

    func testManualChoiceIsPreservedBeforeAndDuringInference() async throws {
        let defaults = try isolatedDefaults()
        let keys = ExerciseIconKeys("Farm walk")
        defaults.set("sled", forKey: keys.manual)
        let resolver = ExerciseIconResolver(defaults: defaults) { _ in
            defaults.set("barbell", forKey: keys.manual)
            return .kettlebell
        }
        await resolver.resolve("Farm walk")
        XCTAssertEqual(defaults.string(forKey: keys.manual), "sled")
        XCTAssertNil(defaults.string(forKey: keys.automatic))
        defaults.removeObject(forKey: keys.manual)
        await resolver.resolve("Farm walk")
        XCTAssertEqual(defaults.string(forKey: keys.manual), "barbell")
        XCTAssertEqual(defaults.string(forKey: keys.automatic), "kettlebell")
    }
}

final class ExerciseEquipmentTests: XCTestCase {
    func testAllEquipmentIconsAreBundledAsTemplates() throws {
        for equipment in ExerciseEquipment.allCases {
            let image = try XCTUnwrap(UIImage(named: equipment.assetName), equipment.assetName)
            XCTAssertEqual(image.renderingMode, .alwaysTemplate, equipment.assetName)
        }
    }

    func testCatalogUsesEveryEquipmentIconWithoutFallingBack() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "strength_workout_names", withExtension: "csv"))
        let names = try String(contentsOf: url, encoding: .utf8).split(whereSeparator: \.isNewline).dropFirst()
        let used = names.map { name in
            let equipment = ExerciseEquipment.suggested(for: String(name))
            XCTAssertNotEqual(equipment, .generic, "Unmapped exercise: \(name)")
            return equipment
        }
        XCTAssertEqual(Set(used), Set(ExerciseEquipment.allCases).subtracting([.generic]))
    }

    func testEquipmentSuggestionsDistinguishMovementVariants() {
        let examples: [(String, ExerciseEquipment)] = [
            ("Bench Press", .barbell), ("Incline DB Bench Press", .dumbbell),
            ("Chest Supported Row", .bench), ("Machine Row", .machine),
            ("Pull-Up", .pullUpBar), ("TRX Push-Up", .rings), ("Push-Up", .bodyweight),
            ("Goblet Squat", .kettlebell), ("Paused Trap-Bar Deadlift", .trapBar),
            ("Cable Crunch", .cable), ("Banded Face Pull", .band),
            ("Medicine Ball Twist", .medicineBall), ("Battle Rope Wave", .rope),
            ("Plate Pinch", .plate), ("Sled Drag", .sled), ("Ab Wheel Rollout", .abWheel)
        ]
        for (name, expected) in examples {
            XCTAssertEqual(ExerciseEquipment.suggested(for: name), expected, name)
        }
    }

    func testCustomExercisesMatchWholeWordsAndIgnoreCaseAndPunctuation() {
        XCTAssertEqual(ExerciseEquipment.normalizedName("  PULL–up  "), "pull up")
        XCTAssertEqual(ExerciseEquipment.suggested(for: "Tempo: KB / Front Squat"), .kettlebell)
        XCTAssertEqual(ExerciseEquipment.suggested(for: "Weighted CHIN–UPS"), .pullUpBar)
        XCTAssertEqual(ExerciseEquipment.suggested(for: "Standing Calf Raise"), .machine)
        XCTAssertEqual(ExerciseEquipment.suggested(for: "DB calf raises"), .dumbbell)
        XCTAssertEqual(ExerciseEquipment.suggested(for: "Spring training"), .generic)
        XCTAssertEqual(ExerciseEquipment.suggested(for: "Personal circuit"), .generic)
        XCTAssertEqual(ExerciseEquipment.suggested(for: ""), .generic)
    }
}

@MainActor
final class WorkoutSessionMigrationTests: XCTestCase {
    // Release each store before reopening the same file. Read the migrated models directly
    // so no service initialization or UI refresh can mask a missing migration step.
    private func checkUpgrade(
        from source: any VersionedSchema.Type,
        seed: (ModelContext) -> Void,
        verify: ([Exercise]) throws -> Void
    ) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("default.store")
        // SwiftData can retain SQLite handles past test teardown. Leave this isolated
        // store in the test host's temporary directory for the OS to reclaim.
        try autoreleasepool {
            let store = try ModelContainer(
                for: Schema(source.models),
                configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
            )
            let context = ModelContext(store)
            seed(context)
            try context.save()
        }

        func readSessions() throws -> [UUID: Set<UUID>] {
            try autoreleasepool {
                let store = try ModelContainer(
                    for: Schema(versionedSchema: FitnessTrackerSchemaV3.self),
                    migrationPlan: FitnessTrackerMigrationPlan.self,
                    configurations: ModelConfiguration(url: url, cloudKitDatabase: .none)
                )
                let context = ModelContext(store)
                let rows = try context.fetch(FetchDescriptor<Exercise>(sortBy: [SortDescriptor(\.date)]))
                let sessions = try context.fetch(FetchDescriptor<WorkoutSession>())
                try verify(rows)
                XCTAssertEqual(sessions.flatMap(\.exercises).map(\.id).sorted(), rows.map(\.id).sorted())
                var membership: [UUID: Set<UUID>] = [:]
                for session in sessions {
                    XCTAssertFalse(session.exercises.isEmpty)
                    XCTAssertTrue(session.exercises.allSatisfy { $0.workoutSession?.id == session.id })
                    membership[session.id] = Set(session.exercises.map(\.id))
                }
                XCTAssertEqual(membership.count, sessions.count)
                return membership
            }
        }

        let migrated = try readSessions()
        let reopened = try readSessions()
        XCTAssertEqual(reopened, migrated)
    }

    func testV0MigratesLegacySetsAndSessionInOneOpen() async throws {
        let id = UUID()
        try checkUpgrade(from: FitnessTrackerSchemaV0.self) { context in
            let set = FitnessTrackerSchemaV0.StrengthSet(weightInLbs: 32.5, reps: 9, restSeconds: 75, rpe: 7)
            let row = FitnessTrackerSchemaV0.Exercise(notes: "Keep", name: "Curl", type: .strength, sets: [set])
            row.id = id
            context.insert(row)
        } verify: { rows in
            XCTAssertEqual(rows.map(\.id), [id])
            let row = try XCTUnwrap(rows.first)
            XCTAssertEqual(row.notes, "Keep")
            XCTAssertNil(row.startedAt)
            XCTAssertNil(row.restBeforeSeconds)
            XCTAssertEqual(row.strengthSets.count, 1)
            let set = try XCTUnwrap(row.strengthSets.first)
            XCTAssertEqual(set.weightInLbs, 32.5)
            XCTAssertEqual(set.reps, 9)
            XCTAssertEqual(set.restSeconds, 75)
            XCTAssertEqual(set.rpe, 7)
        }
    }

    func testV1PreservesOrderedRecordsWithoutInventingRestFromMissingStarts() async throws {
        let sets = [StrengthSetRecord(weightInLbs: 135, reps: 8),
                    StrengthSetRecord(weightInLbs: 145, reps: 6, restSeconds: 90, rpe: 8)]
        let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        try checkUpgrade(from: FitnessTrackerSchemaV1.self) { context in
            context.insert(FitnessTrackerSchemaV1.Exercise(date: noon, name: "Press", type: .strength,
                                                           strengthSets: sets))
            context.insert(FitnessTrackerSchemaV1.Exercise(date: noon.addingTimeInterval(1200),
                                                           name: "Row", type: .strength))
        } verify: { rows in
            XCTAssertEqual(rows.map(\.name), ["Press", "Row"])
            XCTAssertEqual(rows.first?.strengthSets, sets)
            XCTAssertTrue(rows.allSatisfy { $0.restBeforeSeconds == nil })
            XCTAssertEqual(Set(rows.compactMap { $0.workoutSession?.id }).count, 1)
        }
    }

    func testV2BackfillsGapsAndSplitsAtThreeHoursAndMidnight() async throws {
        let midnight = Calendar.current.startOfDay(for: .now)
        let sets = [StrengthSetRecord(weightInLbs: 90, reps: 10)]
        try checkUpgrade(from: FitnessTrackerSchemaV2.self) { context in
            // First session ends exactly three hours after its first exercise started.
            let times = [(-240, -230), (-228, -60), (-59, -50), (5, 10)]
            for (index, (start, end)) in times.enumerated() {
                context.insert(FitnessTrackerSchemaV2.Exercise(
                    date: midnight.addingTimeInterval(TimeInterval(end * 60)),
                    startedAt: midnight.addingTimeInterval(TimeInterval(start * 60)),
                    name: "Row \(index)", type: .strength, strengthSets: sets
                ))
            }
        } verify: { rows in
            XCTAssertEqual(rows.map(\.restBeforeSeconds), [nil, 120, nil, nil])
            XCTAssertEqual(rows.first?.startedAt, midnight.addingTimeInterval(-4 * 3600))
            XCTAssertTrue(rows.allSatisfy { $0.strengthSets == sets })
            let ids = try rows.map { try XCTUnwrap($0.workoutSession?.id) }
            XCTAssertEqual(Set(ids).count, 3)
            XCTAssertEqual(ids.first, ids.dropFirst().first)
        }
    }
}

@MainActor
final class WorkoutSessionWriteTests: XCTestCase {
    private func makeStore() throws -> ModelContainer {
        try ModelContainer(for: Schema(versionedSchema: FitnessTrackerSchemaV3.self),
                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)

    private func exercise(_ name: String, start: Int, end: Int) -> Exercise {
        Exercise(date: noon.addingTimeInterval(TimeInterval(end)),
                 startedAt: noon.addingTimeInterval(TimeInterval(start)),
                 name: name, type: .strength,
                 strengthSets: [StrengthSet(weightInLbs: 90, reps: 8),
                                StrengthSet(weightInLbs: 100, reps: 6, restSeconds: 90)])
    }

    func testSessionKeepsIdentityAndRecomputesGapsAfterEditAndDeletion() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let service = try ExerciseService(modelContext: context)
        let first = exercise("Row", start: 0, end: 300)
        let middle = exercise("Press", start: 390, end: 600)
        let last = exercise("Curl", start: 720, end: 900)
        try service.addExercise(first)
        let sessionID = try XCTUnwrap(first.workoutSession?.id)
        try service.addExercise(last)
        XCTAssertEqual(last.restBeforeSeconds, 420)
        try service.addExercise(middle)
        XCTAssertEqual(middle.restBeforeSeconds, 90)
        XCTAssertEqual(last.restBeforeSeconds, 120)
        let session = try XCTUnwrap(last.workoutSession)
        XCTAssertEqual(session.id, sessionID)
        XCTAssertEqual(session.startedAt, first.startedAt)
        XCTAssertEqual(session.endedAt, last.date)
        XCTAssertEqual(session.exercises.count, 3)
        try service.updateExercise(middle, sets: middle.strengthSets, endedAt: noon.addingTimeInterval(690))
        XCTAssertEqual(last.restBeforeSeconds, 30)
        try service.removeExerciseBulk(idSet: [middle.id])
        let reloaded = try ExerciseService(modelContext: ModelContext(store))
        let groups = try XCTUnwrap(reloaded.groupedWorkoutSessions().first?.workouts)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.exercises.map(\.name), ["Curl", "Row"])
        XCTAssertEqual(reloaded.exercises.map(\.restBeforeSeconds), [420, nil])
        XCTAssertEqual(reloaded.exercises.first?.strengthSets.last?.restSeconds, 90)
        XCTAssertEqual(reloaded.exercises.first?.workoutSession?.id, sessionID)
        try service.removeExerciseBulk(idSet: [first.id])
        XCTAssertNil(last.restBeforeSeconds)
        XCTAssertEqual(session.startedAt, last.startedAt)
        try service.removeExerciseBulk(idSet: [last.id])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 0)
    }

    func testNestedSupersetCountsOnlyIdleTimeAndPreservesHistoryOrder() async throws {
        let store = try makeStore()
        let service = try ExerciseService(modelContext: ModelContext(store))
        let warmup = exercise("Warmup", start: -300, end: 0)
        let parked = exercise("Row", start: 60, end: 1200)
        let nested = exercise("Curl", start: 600, end: 660)
        let last = exercise("Press", start: 1290, end: 1500)
        // The shorter exercise is saved before the parked logger is resumed.
        for row in [warmup, nested, parked, last] { try service.addExercise(row) }

        let reloaded = try ExerciseService(modelContext: ModelContext(store))
        let sessions = try XCTUnwrap(reloaded.groupedWorkoutSessions().first?.workouts)
        XCTAssertEqual(sessions.count, 1)
        let history = try XCTUnwrap(sessions.first?.exercises)
        XCTAssertEqual(history.map(\.name), ["Press", "Row", "Curl", "Warmup"])
        XCTAssertEqual(history.map(\.restBeforeSeconds), [90, 60, 0, nil])
    }

    func testOverlappingSupersetAndEditAcrossSessionBoundary() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let service = try ExerciseService(modelContext: context)
        let first = exercise("Row", start: 0, end: 300)
        let overlapping = exercise("Curl", start: 100, end: 450)
        try service.addExercise(first)
        try service.addExercise(overlapping)
        XCTAssertEqual(overlapping.restBeforeSeconds, 0)
        let originalID = try XCTUnwrap(first.workoutSession?.id)
        try service.updateExercise(overlapping, sets: overlapping.strengthSets,
                                   endedAt: noon.addingTimeInterval(10801))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 2)
        XCTAssertNil(overlapping.restBeforeSeconds)
        XCTAssertNotEqual(overlapping.workoutSession?.id, originalID)
        try service.updateExercise(overlapping, sets: overlapping.strengthSets,
                                   endedAt: noon.addingTimeInterval(450))
        XCTAssertEqual(overlapping.workoutSession?.id, originalID)
        XCTAssertEqual(overlapping.restBeforeSeconds, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
        XCTAssertEqual(try ModelContext(store).fetch(FetchDescriptor<WorkoutSession>()).first?.exercises.count, 2)
    }

    func testDeletingAcrossLocalMidnightDoesNotOrphanTheRemainingExercise() async throws {
        let store = try makeStore()
        let context = ModelContext(store)
        let midnight = Calendar.current.startOfDay(for: noon)
        let earlier = Exercise(date: midnight.addingTimeInterval(-120), name: "Row", type: .strength)
        let later = Exercise(date: midnight.addingTimeInterval(900), startedAt: midnight,
                             name: "Press", type: .strength)
        // A pair grouped in a different time zone now spans two local dates.
        let session = WorkoutSession(startedAt: earlier.effectiveStartedAt, endedAt: later.date)
        session.exercises = [earlier, later]
        later.restBeforeSeconds = 120
        context.insert(session)
        try context.save()
        let service = try ExerciseService(modelContext: context)
        try service.removeExerciseBulk(idSet: [earlier.id])
        XCTAssertEqual(later.workoutSession?.id, session.id)
        XCTAssertEqual(later.workoutSession?.startedAt, midnight)
        XCTAssertNil(later.restBeforeSeconds)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkoutSession>()), 1)
    }

    func testEarlierEndTimeCannotProduceNegativeSessionDurationOrFabricatedRest() async throws {
        let store = try makeStore()
        let service = try ExerciseService(modelContext: ModelContext(store))
        let row = exercise("Row", start: 0, end: 300)
        try service.addExercise(row)
        let end = noon.addingTimeInterval(-60)
        try service.updateExercise(row, sets: row.strengthSets, endedAt: end)
        XCTAssertEqual(row.startedAt, noon)
        XCTAssertEqual(row.workoutSession?.startedAt, end)
        XCTAssertEqual(row.workoutSession?.endedAt, end)
        try service.addExercise(exercise("Press", start: -600, end: -300))
        XCTAssertNil(row.restBeforeSeconds)
    }
}

@MainActor
final class WorkoutStoreTests: XCTestCase {
    private enum Failure: Error { case interrupted }

    private func temporaryStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("default.store")
    }

    private func legacyStore(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(FitnessTrackerSchemaV2.models),
                           configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
    }

    private func currentStore(at url: URL) throws -> ModelContainer {
        try ModelContainer(for: Schema(versionedSchema: FitnessTrackerSchemaV3.self),
                           migrationPlan: FitnessTrackerMigrationPlan.self,
                           configurations: ModelConfiguration(url: url, cloudKitDatabase: .none))
    }

    func testInterruptedUpgradeKeepsOriginalAndRetrySelectsOnlyTheSuccessfulCopy() async throws {
        let original = try temporaryStoreURL()
        let id = UUID()
        let noon = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        try autoreleasepool {
            let source = try legacyStore(at: original)
            let writer = ModelContext(source)
            let exercise = FitnessTrackerSchemaV2.Exercise(
                date: noon, startedAt: noon.addingTimeInterval(-180), name: "Original", type: .strength
            )
            exercise.id = id
            writer.insert(exercise)
            try writer.save()

            // Keep the writer open so the migration must include the latest WAL commits.
            defer { withExtendedLifetime(writer) {} }
            let wal = URL(fileURLWithPath: original.path + "-wal")
            XCTAssertGreaterThan(try wal.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0, 0)
            XCTAssertThrowsError(try WorkoutStore(originalURL: original).open { candidate -> Void in
                XCTAssertNotEqual(candidate, original)
                try autoreleasepool {
                    let context = ModelContext(try currentStore(at: candidate))
                    let rows = try context.fetch(FetchDescriptor<Exercise>())
                    XCTAssertEqual(rows.map(\.id), [id])
                    XCTAssertNotNil(rows.first?.workoutSession)
                    try ExerciseService(modelContext: context).addExercise(Exercise(name: "Interrupted", type: .strength))
                }
                throw Failure.interrupted
            }) { error in
                guard case Failure.interrupted = error else { return XCTFail("Unexpected failure: \(error)") }
            }
        }

        try autoreleasepool {
            let context = ModelContext(try legacyStore(at: original))
            let rows = try context.fetch(FetchDescriptor<FitnessTrackerSchemaV2.Exercise>())
            XCTAssertEqual(rows.map(\.id), [id])
        }

        let active = try WorkoutStore(originalURL: original).open { candidate in
            try autoreleasepool {
                XCTAssertNotEqual(candidate, original)
                let service = try ExerciseService(modelContext: ModelContext(currentStore(at: candidate)))
                XCTAssertEqual(service.exercises.map(\.id), [id])
                try service.addExercise(Exercise(
                    date: noon.addingTimeInterval(240), startedAt: noon.addingTimeInterval(60),
                    name: "New", type: .strength, strengthSets: [
                        StrengthSet(weightInLbs: 35, reps: 10),
                        StrengthSet(weightInLbs: 35, reps: 8, restSeconds: 75),
                    ]
                ))
                return candidate
            }
        }
        try WorkoutStore(originalURL: original).open { candidate in
            try autoreleasepool {
                XCTAssertEqual(candidate, active)
                let context = ModelContext(try currentStore(at: candidate))
                let rows = try context.fetch(FetchDescriptor<Exercise>())
                XCTAssertEqual(rows.map(\.name).sorted(), ["New", "Original"])
                let added = try XCTUnwrap(rows.first { $0.name == "New" })
                XCTAssertEqual(added.workoutSession?.exercises.count, 2)
                XCTAssertEqual(added.restBeforeSeconds, 60)
                XCTAssertEqual(added.orderedStrengthSets.map(\.restSeconds), [nil, 75])
            }
        }

        // An unavailable active file must never cause a silent return to the stale backup.
        let directory = original.deletingLastPathComponent().resolvingSymlinksInPath()
        guard active.resolvingSymlinksInPath().path.hasPrefix(directory.path + "/"), active != original else {
            return XCTFail("Expected the selected copy inside the test directory")
        }
        let selection = directory.appendingPathComponent("WorkoutHistory/selection.json")
        let offline = selection.appendingPathExtension("offline")
        try FileManager.default.moveItem(at: selection, to: offline)
        XCTAssertThrowsError(try WorkoutStore(originalURL: original).open { _ in
            XCTFail("Lost track of the active store and rolled back to the original")
        })
        try FileManager.default.moveItem(at: offline, to: selection)
        try FileManager.default.moveItem(at: active, to: active.appendingPathExtension("offline"))
        XCTAssertThrowsError(try WorkoutStore(originalURL: original).open { _ in
            XCTFail("Opened a replacement store after losing the active file")
        })
    }

    func testFreshAndAlreadyCurrentStoresOpenInPlace() async throws {
        let original = try temporaryStoreURL()
        try WorkoutStore(originalURL: original).open { candidate in
            try autoreleasepool {
                XCTAssertEqual(candidate, original)
                let service = try ExerciseService(modelContext: ModelContext(currentStore(at: candidate)))
                try service.addExercise(Exercise(name: "Row", type: .strength))
            }
        }
        try WorkoutStore(originalURL: original).open { candidate in
            XCTAssertEqual(candidate, original)
            let context = ModelContext(try currentStore(at: candidate))
            XCTAssertEqual(try context.fetch(FetchDescriptor<Exercise>()).map(\.name), ["Row"])
        }
    }
}

@MainActor
final class EditorDismissalTests: XCTestCase {
    func testDownwardFlickMustReachThePaneAndCanCommitAShortDrag() {
        XCTAssertFalse(EditorDismissDragValue(translation: 0, velocity: 1200).shouldDismiss(travel: 320))
        XCTAssertFalse(EditorDismissDragValue(translation: 32, velocity: 0).shouldDismiss(travel: 320))
        XCTAssertTrue(EditorDismissDragValue(translation: 32, velocity: 800).shouldDismiss(travel: 320))
    }

    func testReversingADeepPullCancelsDismissal() {
        XCTAssertTrue(EditorDismissDragValue(translation: 215, velocity: 0).shouldDismiss(travel: 320))
        XCTAssertFalse(EditorDismissDragValue(translation: 215, velocity: -350).shouldDismiss(travel: 320))
    }

    func testSlowPullScalesWithVisiblePaneHeight() {
        let pull = EditorDismissDragValue(translation: 74, velocity: 0)
        XCTAssertTrue(pull.shouldDismiss(travel: 200))
        XCTAssertFalse(pull.shouldDismiss(travel: 320))
    }

    func testReleaseCurvePreservesSpeedWithoutOvershooting() {
        for speed: CGFloat in [0, 150, 900, 3200] {
            let timing = EditorDismissTiming(distance: 65, travel: 320, velocity: speed)
            XCTAssertEqual(timing.first.y / timing.first.x * 65 / timing.duration, speed, accuracy: 0.01)
            XCTAssertLessThanOrEqual(timing.first.y, 1)
            XCTAssertEqual(timing.second.y, 1)
        }
    }
}
