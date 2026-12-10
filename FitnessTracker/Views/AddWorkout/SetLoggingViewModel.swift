import Foundation
import SwiftUI

@MainActor
protocol ExerciseServing: AnyObject {
    func addExercise(_ exercise: Exercise) throws
    func updateExercise(_ exercise: Exercise, sets: [StrengthSet], endedAt: Date) throws
    func getExerciseSuggestions(exerciseName: String) -> [String]
    func lastExerciseSession(matching name: String) -> Exercise?
}

extension ExerciseService: ExerciseServing {}

@MainActor
protocol HealthKitManaging: AnyObject {
    func mostRecentBodyMassInPounds() async -> Double?
}

extension HealthKitManager: HealthKitManaging {}

struct StrengthSetData: Identifiable, Codable {
    let id: UUID
    var weightInLbs: Double
    var reps: Int
    var restSeconds: Int?
    var rpe: Int?
    var isCompleted: Bool
    // Draft only. Corrections can change which completion preceded a set.
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        weightInLbs: Double,
        reps: Int,
        restSeconds: Int? = nil,
        rpe: Int? = nil,
        isCompleted: Bool = false
    ) {
        self.id = id
        self.weightInLbs = weightInLbs
        self.reps = reps
        self.restSeconds = restSeconds
        self.rpe = rpe
        self.isCompleted = isCompleted
    }
}

struct FocusIndex: Equatable, Hashable {
    var setIndex: Int
    var type: RecordType

    static let initial = FocusIndex(setIndex: 0, type: .weight)

    func next() -> FocusIndex {
        switch type {
        case .weight: return FocusIndex(setIndex: setIndex, type: .rep)
        case .rep: return FocusIndex(setIndex: setIndex + 1, type: .weight)
        }
    }
}

enum SetLoggingMode {
    case add(exerciseName: String, pendingSession: PendingSetLoggingSession?)
    case edit(exercise: Exercise)
}

enum AISuggestionInsertionMode {
    case replace
    case append
}

@MainActor
class SetLoggingViewModel: ObservableObject {

    let sessionID: UUID
    @Published private(set) var isMinimized = false
    @Published private var hasFinished = false

    var canResume: Bool { isInAddMode && !hasFinished }

    @Published var editMode: NumberEditMode = .overwrite

    @Published var selectedExercise: String = ""

    private var setsRevision = 0
    @Published var sets: [StrengthSetData] = [] {
        didSet {
            setsRevision += 1
            persistPendingSessionIfNeeded()
        }
    }

    @Published var isGeneratingRecommendations = false
    @Published var recommendationError: String?
    @Published var workoutEndedAt: Date = .now

    @Published var currentFocusIndexState: FocusIndex? = nil {
        didSet {
            editMode = .overwrite
        }
    }

    private let mode: SetLoggingMode
    private let exerciseService: any ExerciseServing
    private let healthKitManager: any HealthKitManaging
    private let recommend: (Int, String) async throws -> SetRecommendation
    private var isNewExerciseSession = false
    private var startedAt: Date?
    @Published private(set) var stopwatchStartedAt: Date?

    init(
        mode: SetLoggingMode,
        exerciseService: any ExerciseServing,
        healthKitManager: any HealthKitManaging,
        initiallyMinimized: Bool = false,
        recommend: @escaping (Int, String) async throws -> SetRecommendation = { weight, exercise in
            try await SuggestFullSetForExercise(
                userWeight: weight,
                userHeight: "5 foot 7",
                workoutName: exercise
            ).respond().content
        }
    ) {
        self.mode = mode
        self.recommend = recommend
        self.exerciseService = exerciseService
        self.healthKitManager = healthKitManager

        switch mode {
        case .add(let exerciseName, let pendingSession):
            sessionID = pendingSession?.id ?? UUID()
            isMinimized = initiallyMinimized
            selectedExercise = exerciseName
            workoutEndedAt = Date()

            if let pendingSession {
                var restored = pendingSession.sets
                startedAt = pendingSession.startedAt ?? Date()
                stopwatchStartedAt = pendingSession.stopwatchStartedAt
                // Older drafts only recorded the last stopwatch start.
                if let stopwatchStartedAt, !restored.contains(where: { $0.completedAt != nil }),
                   let last = restored.lastIndex(where: { $0.isCompleted }) {
                    restored[last].completedAt = stopwatchStartedAt
                }
                // Initializing the wrapper bypasses the change observer. Loading a parked
                // draft must not write a partial snapshot back to the minimized collection.
                _sets = Published(initialValue: restored)
                isNewExerciseSession = pendingSession.isNewExercise
            } else {
                startedAt = Date()
                let lastSession = exerciseService.lastExerciseSession(matching: exerciseName)
                sets = lastSession?.orderedStrengthSets.map {
                    StrengthSetData(weightInLbs: $0.weightInLbs, reps: $0.reps)
                } ?? []
                isNewExerciseSession = lastSession?.orderedStrengthSets.isEmpty ?? true
            }
            // Loading the parked collection is read-only. Only activation claims the restore slot.
            if !isMinimized {
                SetLoggingSessionStore.save(pendingSessionSnapshot)
            }
        case .edit(let exercise):
            sessionID = UUID()
            selectedExercise = exercise.name
            workoutEndedAt = exercise.date
            sets = exercise.orderedStrengthSets.map {
                StrengthSetData(id: $0.id, weightInLbs: $0.weightInLbs, reps: $0.reps,
                                restSeconds: $0.restSeconds, rpe: $0.rpe, isCompleted: true)
            }
        }
    }

    func saveWorkout() -> Bool {
        guard !hasFinished else { return false }
        let completed = sets.filter { $0.isCompleted && $0.reps > 0 }.map {
            StrengthSet(id: $0.id, weightInLbs: $0.weightInLbs, reps: $0.reps,
                        restSeconds: $0.restSeconds, rpe: $0.rpe)
        }
        guard !completed.isEmpty else { return false }

        do {
            switch mode {
            case .add:
                let completedAt = Date()
                let exercise = Exercise(
                    date: completedAt,
                    startedAt: startedAt ?? completedAt.addingTimeInterval(-Exercise.legacyStartedAtFallbackInterval),
                    name: selectedExercise,
                    type: .strength,
                    strengthSets: completed
                )
                try exerciseService.addExercise(exercise)
            case .edit(let exercise):
                try exerciseService.updateExercise(exercise, sets: completed, endedAt: workoutEndedAt)
            }
        } catch {
            // Keep the draft, stopwatch, and editor intact for a retry.
            return false
        }

        finishSession()
        return true
    }

    func minimize() {
        guard canResume, !isMinimized else { return }
        loseFocus()
        isMinimized = true
        persistPendingSessionIfNeeded()
        SetLoggingSessionStore.clearActive(ifOwnedBy: sessionID)
    }

    func resume() {
        guard canResume else { return }
        isMinimized = false
        SetLoggingSessionStore.clearRestoreRequest()
        // Write the destination before removing the parked copy. Only an
        // explicit activation may replace another draft's active slot.
        if SetLoggingSessionStore.save(pendingSessionSnapshot) {
            SetLoggingSessionStore.removeMinimized(id: sessionID)
        }
    }

    func discard() {
        guard canResume else { return }
        loseFocus()
        finishSession()
    }

    private func finishSession() {
        hasFinished = true
        isGeneratingRecommendations = false
        guard isInAddMode else { return }
        stopStopwatch()
        SetLoggingSessionStore.clearActive(ifOwnedBy: sessionID)
        SetLoggingSessionStore.removeMinimized(id: sessionID)
    }

    var isInAddMode: Bool {
        if case .add = mode {
            return true
        }
        return false
    }

    var shouldShowEndTimeEditor: Bool {
        !isInAddMode
    }

    var isEmptyStateForAIRecommendation: Bool {
        isInAddMode && sets.isEmpty
    }

    var shouldShowAIToolbarButton: Bool {
        isInAddMode && !sets.isEmpty
    }

    func generateSuggestedSetForEmptyState() {
        generateWeightAndSetSuggestion(insertionMode: .replace)
    }

    @discardableResult
    func generateWeightAndSetSuggestion(insertionMode: AISuggestionInsertionMode) -> Task<Void, Never>? {
        guard !isGeneratingRecommendations, !hasFinished else { return nil }
        let requestedRevision = setsRevision
        recommendationError = nil
        isGeneratingRecommendations = true
        return Task { [weak self] in
            guard let self else { return }
            defer { self.isGeneratingRecommendations = false }
            let userWeight = await self.resolveUserWeightInLbs()
            guard !self.hasFinished else { return }
            do {
                let content = try await self.recommend(userWeight, self.selectedExercise)
                guard !self.hasFinished else { return }
                // A replacement only applies to the sets the user agreed to replace.
                if insertionMode == .replace, self.setsRevision != requestedRevision { return }
                self.applyRecommendation(content, insertionMode: insertionMode)
            } catch {
                guard !self.hasFinished else { return }
                self.recommendationError = "Recommendations aren't available right now. You can still add sets manually."
            }
        }
    }

    private func resolveUserWeightInLbs() async -> Int {
        guard let weight = await healthKitManager.mostRecentBodyMassInPounds() else {
            return 155
        }
        return max(1, Int(weight.rounded()))
    }

    private func applyRecommendation(
        _ recommendation: SetRecommendation,
        insertionMode: AISuggestionInsertionMode
    ) {
        var recommendedSets: [StrengthSetData] = [
            StrengthSetData(
                weightInLbs: Double(recommendation.warmupWeight),
                reps: Int(recommendation.warmupReps)
            )
        ]
        for _ in 0..<recommendation.setCount {
            recommendedSets.append(
                StrengthSetData(
                    weightInLbs: Double(recommendation.terminalWeight),
                    reps: Int(recommendation.terminalReps)
                )
            )
        }

        switch insertionMode {
        case .replace:
            currentFocusIndexState = nil
            applySetChanges(recommendedSets)
        case .append:
            sets.append(contentsOf: recommendedSets)
        }

        if !isMinimized, currentFocusIndexState == nil, !sets.isEmpty {
            withAnimation {
                currentFocusIndexState = .initial
            }
        }
    }

    var isFocused: Bool {
        currentFocusIndexState != nil
    }

    var hasCompletedAnySet: Bool {
        return completedSetCount > 0
    }

    func toggleSetCompletion(setIndex: Int, at date: Date = .now) {
        guard sets.indices.contains(setIndex), sets[setIndex].reps > 0 else { return }
        withAnimation {
            setCompletion(!sets[setIndex].isCompleted, index: setIndex, at: date)
        }
    }

    private func setCompletion(_ completed: Bool, index: Int, at date: Date) {
        guard sets[index].isCompleted != completed else { return }
        var updated = sets
        updated[index].isCompleted = completed
        if isInAddMode {
            updated[index].completedAt = completed ? date : nil
            updated[index].restSeconds = nil
        }
        applySetChanges(updated)
    }

    private func applySetChanges(_ updated: [StrengthSetData]) {
        guard canResume else {
            // Editing history must never measure time spent in the editor.
            sets = updated
            return
        }
        var revised = updated
        // Rest is the stopwatch interval before this completion, even when
        // the user checks cards out of order. Keep display order unchanged.
        let timeline = revised.indices.compactMap { index in
            revised[index].completedAt.map { (index: index, date: $0) }
        }.sorted { $0.date < $1.date }
        var previous: Date?
        for (index, date) in timeline {
            if let previous {
                revised[index].restSeconds = Int(date.timeIntervalSince(previous))
            } else if sets.compactMap(\.completedAt).contains(where: { $0 < date }) {
                // The former first completion was removed. Otherwise keep
                // any rest already recorded in a legacy draft.
                revised[index].restSeconds = nil
            }
            previous = date
        }
        let wasRunning = isStopwatchRunning
        stopwatchStartedAt = previous
        sets = revised
        if previous == nil && wasRunning {
            stopStopwatch()
        } else {
            syncStopwatchActivity()
        }
    }

    var focusedFieldType: RecordType? {
        return currentFocusIndexState?.type
    }

    var focusedSetID: UUID? {
        guard let setIndex = currentFocusIndexState?.setIndex,
              sets.indices.contains(setIndex)
        else {
            return nil
        }
        return sets[setIndex].id
    }

    func isFocused(at setIndex: Int, type: RecordType) -> Bool {
        currentFocusIndexState == FocusIndex(setIndex: setIndex, type: type)
    }

    func isFocusedAndOverwriteEnabled(at setIndex: Int, type: RecordType) -> Bool {
        currentFocusIndexState == FocusIndex(setIndex: setIndex, type: type) && editMode == .overwrite
    }

    func setFocus(setIndex: Int, type: RecordType) {
        assert(setIndex < sets.count)
        withAnimation {
            currentFocusIndexState = FocusIndex(setIndex: setIndex, type: type)
        }
    }

    func onNumberPadReturn(at date: Date = .now) {
        if let index = currentFocusIndexState?.setIndex,
           currentFocusIndexState?.type == .rep,
           sets[index].reps == 0 { return }
        let nextFocus = currentFocusIndexState?.next()
        withAnimation {
            if currentFocusIndexState?.type == .rep,
               let setIndex = currentFocusIndexState?.setIndex
            {
                setCompletion(true, index: setIndex, at: date)
            }
            currentFocusIndexState = nextFocus
        }
        if let currentFocusIndexState,
           currentFocusIndexState.setIndex + 1 > sets.count
        {
            addSet()
        }
    }

    func deleteSet(at offsets: IndexSet) {
        withAnimation {
            var focusedIndexId: UUID?
            if let focusedIndex = currentFocusIndexState?.setIndex
            {
                if offsets.contains(focusedIndex) {
                    currentFocusIndexState = nil
                } else {
                    focusedIndexId = sets[focusedIndex].id
                }

            }
            var updated = sets
            updated.remove(atOffsets: offsets)
            applySetChanges(updated)
            if let setIndex = sets.firstIndex(where: { $0.id == focusedIndexId }),
               let prevFocusedType = currentFocusIndexState?.type {
                currentFocusIndexState = .init(setIndex: setIndex, type: prevFocusedType)
            }

        }
    }

    func addSet() {
        let lastSet = sets.last
        withAnimation {
            sets.append(StrengthSetData(weightInLbs: lastSet?.weightInLbs ?? 0, reps: lastSet?.reps ?? 0))
        }
    }

    func loseFocus() {
        withAnimation {
            currentFocusIndexState = nil
        }
    }

    func onAppear() {
        syncStopwatchActivity()
    }

    private func syncStopwatchActivity() {
        if canResume, let stopwatchStartedAt {
            WorkoutStopwatchLiveActivityController.shared.restartStopwatch(
                sessionID: sessionID,
                exerciseName: selectedExercise,
                completedSetCount: completedSetCount,
                startedAt: stopwatchStartedAt
            )
        }
    }

    var numberPadValueBinding: Binding<Int>? {
        guard let currentFocusIndexState,
              currentFocusIndexState.type == .rep,
              sets.indices.contains(currentFocusIndexState.setIndex)
        else {
            return nil
        }
        return Binding<Int>(
            get: { [weak self] in
                guard let self, sets.indices.contains(currentFocusIndexState.setIndex) else { return 0 }
                return sets[currentFocusIndexState.setIndex].reps
            },
            set: { [weak self] value in
                guard let self, sets.indices.contains(currentFocusIndexState.setIndex) else { return }
                let index = currentFocusIndexState.setIndex
                if value == 0 { setCompletion(false, index: index, at: .now) }
                sets[index].reps = value
            })
    }

    var focusedWeightValueBinding: Binding<Double>? {
        guard let currentFocusIndexState,
              currentFocusIndexState.type == .weight,
              sets.indices.contains(currentFocusIndexState.setIndex)
        else {
            return nil
        }

        return Binding<Double>(
            get: { [weak self] in
                guard let self, sets.indices.contains(currentFocusIndexState.setIndex) else { return 0 }
                return sets[currentFocusIndexState.setIndex].weightInLbs
            },
            set: { [weak self] value in
                guard let self, sets.indices.contains(currentFocusIndexState.setIndex) else { return }
                sets[currentFocusIndexState.setIndex].weightInLbs = max(0, value)
            }
        )
    }

    var isStopwatchRunning: Bool {
        stopwatchStartedAt != nil
    }

    var completedSetCount: Int {
        sets.filter { $0.isCompleted && $0.reps > 0 }.count
    }

    func stopwatchElapsedSeconds(at date: Date = Date()) -> Int {
        guard let stopwatchStartedAt else { return 0 }
        return max(0, Int(date.timeIntervalSince(stopwatchStartedAt)))
    }

    func formattedStopwatchElapsed(at date: Date = Date()) -> String {
        let elapsedSeconds = stopwatchElapsedSeconds(at: date)
        let hours = elapsedSeconds / 3600
        let minutes = (elapsedSeconds % 3600) / 60
        let seconds = elapsedSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    private func stopStopwatch() {
        stopwatchStartedAt = nil
        WorkoutStopwatchLiveActivityController.shared.stopStopwatch(sessionID: sessionID)
    }

    @discardableResult
    func persistPendingSessionIfNeeded() -> Bool {
        guard canResume else { return false }

        if isMinimized {
            SetLoggingSessionStore.saveMinimized(pendingSessionSnapshot)
            return false
        }
        // A disappearing view or late recommendation from an older logger
        // must never overwrite whichever workout is currently active.
        guard SetLoggingSessionStore.load()?.id == sessionID else { return false }
        return SetLoggingSessionStore.save(pendingSessionSnapshot)
    }

    private var pendingSessionSnapshot: PendingSetLoggingSession {
        PendingSetLoggingSession(
            id: sessionID,
            exerciseName: selectedExercise,
            sets: sets,
            startedAt: startedAt,
            stopwatchStartedAt: stopwatchStartedAt,
            isNewExercise: isNewExerciseSession
        )
    }
}

extension SetLoggingViewModel {
    static var mocked: SetLoggingViewModel {
        let exerciseService: ExerciseService = Container.shared.resolve(ExerciseService.self)
        let healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)
        let viewModel = SetLoggingViewModel(
            mode: .add(exerciseName: "Bench Press", pendingSession: nil),
            exerciseService: exerciseService,
            healthKitManager: healthKitManager
        )
        viewModel.sets = [
            StrengthSetData(weightInLbs: 200, reps: 10),
            StrengthSetData(weightInLbs: 200, reps: 10),
            StrengthSetData(weightInLbs: 200, reps: 10)
        ]
        return viewModel
    }
}
