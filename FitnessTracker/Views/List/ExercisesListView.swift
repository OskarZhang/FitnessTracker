import SwiftUI

private extension EnvironmentValues {
    var workoutToolbarEdge: HorizontalEdge? {
        if #available(iOS 27.1, *) { return toolbarVerticalEdge }
        return nil
    }
}

// In a split layout only the column next to the system bar can host the button.
private struct WorkoutLauncherToolbar: ViewModifier {
    @Environment(\.workoutToolbarEdge) private var edge
    let launcher: MinimizedWorkoutLauncher

    func body(content: Content) -> some View {
        content.toolbar {
            if #available(iOS 27.1, *), edge != nil, !launcher.sessions.isEmpty {
                ToolbarItem(placement: .bottomBar) {
                    launcher.workoutLauncherGroup().fixedSize()
                }
                .sharedBackgroundVisibility(.hidden)
                .axisBehavior(.verticalPreferred)
                .visibilityPriority(.high)
            }
        }
    }
}

struct ExercisesListView: View {
    @Environment(\.workoutToolbarEdge) private var toolbarEdge
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var exerciseService: ExerciseService = Container.shared.resolve(ExerciseService.self)
    @StateObject private var healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)

    @State private var isAddingWorkout = false
    @State private var isShowingSettings = false
    @State private var hasAutoRestoredPendingSession = false
    @State private var selectedExerciseID: UUID?
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .sidebar
    @State private var editSession: EditWorkoutSession?
    @State private var addWorkoutFlow: AddWorkoutViewModel?
    @State private var minimizedWorkouts: [SetLoggingViewModel] = []
    @State private var hasLoadedMinimizedWorkouts = false
    @State private var isWorkoutSwitcherExpanded = false
    @State private var draftToDiscard: SetLoggingViewModel?
    @State private var deferredDeepLink: URL?

    @State private var showDeleteError = false
    @State private var groupedExercises: [ExerciseDayGroup] = []

    var body: some View {
        // Keep the same navigation hierarchy as available width changes. The
        // system collapses this selection into a list/detail stack on the cover.
        NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
            historyContent
                .modifier(workoutLauncherToolbar)
                .contentMargins(.bottom, minimizedContentInset, for: .scrollContent)
                .navigationTitle("Workout Log")
                .navigationBarTitleDisplayMode(.large)
                .navigationSplitViewColumnWidth(min: 320, ideal: 380, max: 440)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Settings", systemImage: "gearshape") {
                            isWorkoutSwitcherExpanded = false
                            isShowingSettings = true
                        }
                        .accessibilityIdentifier("home.settingsButton")
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Add workout", systemImage: "plus", action: startAddingWorkout)
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glassProminent)
                            .accessibilityHint("Starts a new workout")
                            .accessibilityIdentifier("home.addWorkoutButton")
                    }
                }
        } detail: {
            ZStack {
                SkeuomorphicScreenBackground()
                if let selectedExerciseID, let exercise = exercise(withID: selectedExerciseID) {
                    WorkoutDetailView(exercise: exercise) {
                        startEditing(exercise)
                    }
                    .contentMargins(.bottom, minimizedContentInset, for: .scrollContent)
                    .id(exercise.id)
                } else {
                    ContentUnavailableView {
                        Label(selectedExerciseID == nil ? "Workout history" : "Workout not found", systemImage: "dumbbell")
                    } description: {
                        Text(selectedExerciseID != nil
                             ? "This workout is no longer in your history."
                             : exerciseService.exercises.isEmpty
                                ? "Log a workout to start building your history."
                                : "Select a workout to see its sets and progress.")
                    }
                    .accessibilityIdentifier("home.detailPlaceholder")
                }
            }
            .modifier(workoutLauncherToolbar)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(HomeFormHardware.accent)
        .overlay(alignment: .bottomTrailing) {
            GeometryReader { geometry in
                ZStack(alignment: .bottomTrailing) {
                    if isWorkoutSwitcherExpanded {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { isWorkoutSwitcherExpanded = false }
                            .accessibilityHidden(true)
                    }
                    if !minimizedWorkouts.isEmpty {
                        MinimizedWorkoutStack(
                            toolbarEdge: toolbarEdge,
                            sessions: minimizedWorkouts,
                            isExpanded: $isWorkoutSwitcherExpanded,
                            availableHeight: geometry.size.height - FormLayoutMetrics.screenMargin * 2,
                            onResume: resumeWorkout,
                            onDiscard: requestDiscard,
                            onAdd: startAddingWorkout
                        )
                        .padding(FormLayoutMetrics.screenMargin)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .onChange(of: minimizedWorkouts.map(\.sessionID)) { _, _ in isWorkoutSwitcherExpanded = false }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.85), value: minimizedWorkouts.map(\.sessionID))
        .sheet(item: Binding(
            get: { isAddingWorkout ? addWorkoutFlow : nil },
            set: { isAddingWorkout = $0 != nil }
        ), onDismiss: finishAddWorkoutPresentation) { flow in
            AddWorkoutView(isPresented: $isAddingWorkout, viewModel: flow)
                .dynamicTypeSize(dynamicTypeSize)
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
                .dynamicTypeSize(dynamicTypeSize)
        }
        .sheet(item: $editSession) { session in
            // A logger is a focused task with its own adaptive regions; hosting
            // it separately keeps it out of the history split-view hierarchy.
            NavigationStack {
                SetLoggingView(viewModel: session.viewModel, onSave: {
                    // A time edit can split a session without changing exercise order.
                    fetchGroupedExercises()
                    editSession = nil
                })
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") {
                            editSession = nil
                        }
                        .accessibilityIdentifier("setLogging.cancelEditButton")
                    }
                }
            }
            .dynamicTypeSize(dynamicTypeSize)
            .presentationSizing(.page)
        }
        .confirmationDialog("Discard workout?", isPresented: Binding(
            get: { draftToDiscard != nil },
            set: { if !$0 { draftToDiscard = nil } }
        ), titleVisibility: .visible, presenting: draftToDiscard) { draft in
            Button("Discard workout", role: .destructive) {
                draft.discard()
                minimizedWorkouts.removeAll { $0.sessionID == draft.sessionID }
                draftToDiscard = nil
            }
            Button("Keep workout", role: .cancel) { draftToDiscard = nil }
        } message: { draft in
            Text("The unfinished sets for \(draft.selectedExercise) will be removed.")
        }
        .onChange(of: exerciseService.exercises) { _, _ in
            fetchGroupedExercises()
            if let selectedExerciseID, exercise(withID: selectedExerciseID) == nil {
                self.selectedExerciseID = nil
                preferredCompactColumn = .sidebar
                editSession = nil
            }
        }
        .alert("Couldn't delete workout", isPresented: $showDeleteError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your workout is still in your history. Please try again.")
        }
        .onAppear {
            fetchGroupedExercises()
            if !hasLoadedMinimizedWorkouts {
                hasLoadedMinimizedWorkouts = true
                minimizedWorkouts = SetLoggingSessionStore.loadMinimized().map { session in
                    SetLoggingViewModel(
                        mode: .add(exerciseName: session.exerciseName, pendingSession: session),
                        exerciseService: exerciseService,
                        healthKitManager: healthKitManager,
                        initiallyMinimized: true
                    )
                }
            }
            if !hasAutoRestoredPendingSession {
                hasAutoRestoredPendingSession = true
                if SetLoggingSessionStore.shouldRestoreOnNextLaunch {
                    addWorkoutFlow = makeAddWorkoutFlow()
                    // Recover an interrupted transfer between the parked and
                    // active stores without displaying the same draft twice.
                    if let session = addWorkoutFlow?.setLoggingViewModel {
                        minimizedWorkouts.removeAll { $0.sessionID == session.sessionID }
                        SetLoggingSessionStore.removeMinimized(id: session.sessionID)
                    }
                    isAddingWorkout = true
                }
            }
        }
        .onOpenURL { url in
            handleDeepLink(url: url)
        }
    }

    private var historyContent: some View {
        ZStack {
            SkeuomorphicScreenBackground()
            if exerciseService.exercises.isEmpty {
                ScrollView {
                    EmptyExercisesStateView(onAdd: startAddingWorkout)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            } else {
                List(selection: $selectedExerciseID) {
                    if !groupedExercises.isEmpty {
                        Section {
                            WeeklyProgressView(trainingDays: Set(groupedExercises.map(\.date)), toolbarEdge: toolbarEdge)
                        }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                    }
                    ForEach(groupedExercises) { group in
                        Section(header: HomeWorkoutDayHeader(title: group.date.customFormatted)
                            .listRowInsets(.horizontal, 0)) {
                            ForEach(group.workouts) { workout in
                                WorkoutDurationHeaderView(workout: workout)
                                ForEach(workout.exercises) { exercise in
                                    HomeWorkoutNavigationLink(
                                        exercise: exercise,
                                        isSelected: selectedExerciseID == exercise.id
                                    )
                                    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 7, trailing: 0))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                                }
                                .onDelete { offsets in
                                    deleteWorkouts(workout: workout, offsets: offsets)
                                }
                            }
                        }
                        .listRowBackground(Color.clear)
                        .listSectionMargins(.horizontal, FormLayoutMetrics.screenMargin)
                    }
                }
                .listStyle(.grouped)
                .listSectionSpacing(8)
                .contentMargins(.top, 0, for: .scrollContent)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
            }
        }
    }

    private func startAddingWorkout() {
        guard !isAddingWorkout, addWorkoutFlow == nil else { return }
        isWorkoutSwitcherExpanded = false
        // Explicit entry must never consume a pending kill/restore session.
        SetLoggingSessionStore.clearRestoreRequest()
        addWorkoutFlow = makeAddWorkoutFlow()
        isAddingWorkout = true
    }

    private var workoutLauncherToolbar: WorkoutLauncherToolbar {
        WorkoutLauncherToolbar(launcher: MinimizedWorkoutLauncher(
            sessions: minimizedWorkouts, isExpanded: $isWorkoutSwitcherExpanded,
            inToolbar: true, onResume: resumeWorkout, onDiscard: requestDiscard
        ))
    }

    private func requestDiscard(_ session: SetLoggingViewModel) {
        isWorkoutSwitcherExpanded = false
        draftToDiscard = session
    }

    private var minimizedContentInset: CGFloat {
        // A toolbar button never covers the scroll content. Opening the picker
        // must leave the list at the same offset in both layouts.
        guard toolbarEdge == nil, !minimizedWorkouts.isEmpty else { return 0 }
        return MinimizedWorkoutLauncher.floatingSize + FormLayoutMetrics.screenMargin * 2
    }

    private func makeAddWorkoutFlow(resuming session: SetLoggingViewModel? = nil) -> AddWorkoutViewModel {
        AddWorkoutViewModel(
            exerciseService: exerciseService,
            healthKitManager: healthKitManager,
            resumingSession: session
        )
    }

    private func resumeWorkout(_ session: SetLoggingViewModel) {
        guard !isAddingWorkout, addWorkoutFlow == nil, session.canResume else { return }
        isWorkoutSwitcherExpanded = false
        SetLoggingSessionStore.clearRestoreRequest()
        session.resume()
        minimizedWorkouts.removeAll { $0.sessionID == session.sessionID }
        addWorkoutFlow = makeAddWorkoutFlow(resuming: session)
        isAddingWorkout = true
    }

    private func finishAddWorkoutPresentation() {
        // Interactive dismissal parks the same logger. Save/discard mark it
        // finished first, so this callback can never recreate a finished draft.
        if let session = addWorkoutFlow?.setLoggingViewModel, session.canResume {
            session.minimize()
            if !minimizedWorkouts.contains(where: { $0.sessionID == session.sessionID }) {
                minimizedWorkouts.append(session)
            }
        }
        addWorkoutFlow = nil
        if let deferredDeepLink {
            self.deferredDeepLink = nil
            handleDeepLink(url: deferredDeepLink)
        }
    }

    private func startEditing(_ exercise: Exercise) {
        guard exercise.type == .strength else { return }
        isWorkoutSwitcherExpanded = false
        editSession = EditWorkoutSession(viewModel: SetLoggingViewModel(
            mode: .edit(exercise: exercise),
            exerciseService: exerciseService,
            healthKitManager: healthKitManager
        ))
    }

    private func fetchGroupedExercises() {
        groupedExercises = exerciseService.groupedWorkoutSessions()
    }

    private func deleteWorkouts(workout: ExerciseWorkoutGroup, offsets: IndexSet) {
        withAnimation {
            guard offsets.allSatisfy(workout.exercises.indices.contains) else { return }
            let ids = Set(offsets.map { workout.exercises[$0].id })
            do {
                try exerciseService.removeExerciseBulk(idSet: ids)
            } catch {
                showDeleteError = true
            }
        }
    }

    private func exercise(withID id: UUID) -> Exercise? {
        exerciseService.exercises.first { $0.id == id }
    }

    private func latestExerciseID() -> UUID? {
        exerciseService.exercises.first?.id
    }

    private func handleDeepLink(url: URL) {
        guard let target = DeepLinkTarget(url: url, latestExerciseID: latestExerciseID()) else { return }
        isWorkoutSwitcherExpanded = false

        if addWorkoutFlow != nil {
            deferredDeepLink = url
            isAddingWorkout = false
            return
        }

        isAddingWorkout = false
        isShowingSettings = false
        editSession = nil

        switch target {
        case .home:
            selectedExerciseID = nil
            preferredCompactColumn = .sidebar
        case .addWorkout:
            selectedExerciseID = nil
            preferredCompactColumn = .sidebar
            startAddingWorkout()
        case .settings:
            selectedExerciseID = nil
            preferredCompactColumn = .sidebar
            isShowingSettings = true
        case let .workoutDetail(id):
            selectedExerciseID = id
            preferredCompactColumn = .detail
        case let .workoutEdit(id):
            selectedExerciseID = id
            preferredCompactColumn = .detail
            if let exercise = exercise(withID: id) {
                startEditing(exercise)
            }
        }
    }
}

/// Retain the editor independently of the adaptive history's view tree. A new
/// draft is created only for an explicit Edit action, never for a size change.
private struct EditWorkoutSession: Identifiable {
    let id = UUID()
    let viewModel: SetLoggingViewModel
}

/// Keep native list navigation and cancellation while making touch-down
/// feedback explicit: value-based links do not forward it to ButtonStyle.
private struct HomeWorkoutNavigationLink: View {
    let exercise: Exercise
    let isSelected: Bool
    @State private var isPressed = false

    var body: some View {
        NavigationLink(value: exercise.id) {
            WorkoutRowView(exercise: exercise)
                .modifier(HomeWorkoutRowPressStyle(isPressed: isPressed))
                .overlay {
                    RoundedRectangle(cornerRadius: FormLayoutMetrics.cardCornerRadius)
                        .strokeBorder(HomeFormHardware.accent.opacity(isSelected ? 0.8 : 0), lineWidth: 2)
                }
                .background {
                    HomeWorkoutRowPressObserver { isPressed = $0 }
                }
        }
        .accessibilityIdentifier("home.workoutRow.\(exercise.name)")
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }
}

private enum DeepLinkTarget {
    case home
    case addWorkout
    case settings
    case workoutDetail(UUID)
    case workoutEdit(UUID)

    init?(url: URL, latestExerciseID: UUID?) {
        guard let scheme = url.scheme?.lowercased(), scheme == "fitnesstracker" else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let pathComponents = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "home":
            self = .home
        case "add":
            self = .addWorkout
        case "settings":
            self = .settings
        case "workout":
            guard let first = pathComponents.first else { return nil }
            let id: UUID?
            if first.lowercased() == "latest" {
                id = latestExerciseID
            } else {
                id = UUID(uuidString: first)
            }
            guard let resolvedID = id else { return nil }
            if pathComponents.dropFirst().first?.lowercased() == "edit" {
                self = .workoutEdit(resolvedID)
            } else {
                self = .workoutDetail(resolvedID)
            }
        default:
            return nil
        }
    }
}

private struct EmptyExercisesStateView: View {
    let onAdd: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 20) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(
                        colorScheme == .dark
                            ? HomeFormHardware.accent
                            : Color.primary.opacity(0.86)
                    )
                .frame(width: 60, height: 60)
                .background {
                    Circle()
                        .fill(FormPalette.recessed(for: colorScheme))
                }
                .overlay {
                    Circle()
                        .strokeBorder(FormPalette.hairline(for: colorScheme), lineWidth: 1)
                }

            VStack(spacing: 5) {
                Text("Start your first workout")
                    .font(.title3.weight(.bold))

                Text("Your recent exercises and progress will appear here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("home.emptyStateText")
            }
            Button(action: onAdd) {
                Text("Log your first workout")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
                .buttonStyle(WorkoutFormButtonStyle(kind: .accent))
                .accessibilityIdentifier("home.emptyStateAddButton")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 24)
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius)
        .padding(.horizontal, FormLayoutMetrics.screenMargin)
        .padding(.top, 28)
        .padding(.bottom, 24)
    }
}

private struct HomeWorkoutDayHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.title3.bold())
            .foregroundStyle(Color(uiColor: .label))
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
    }
}

private struct WorkoutDurationHeaderView: View {
    let workout: ExerciseWorkoutGroup

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock")
                .font(.system(size: 11, weight: .bold))

            Text("\(workout.duration.formattedWorkoutDuration) · \(workout.exercises.count) \(workout.exercises.count == 1 ? "exercise" : "exercises")")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)
        .padding(.vertical, 6)
        .accessibilityIdentifier("home.workoutDuration.\(workout.id)")
        .listRowInsets(
            EdgeInsets(
                top: 12,
                leading: 0,
                bottom: 2,
                trailing: 0
            )
        )
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

#Preview {
    ExercisesListView()
}

private extension Date {
    var customFormatted: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) {
            return "Today"
        } else if calendar.isDateInYesterday(self) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            return formatter.string(from: self)
        }

    }
}

private extension TimeInterval {
    var formattedWorkoutDuration: String {
        let totalMinutes = Int((self / 60).rounded())
        guard totalMinutes > 0 else { return "<1 min" }

        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours == 0 {
            return "\(minutes) min"
        }

        if minutes == 0 {
            return "\(hours) hr"
        }

        return "\(hours) hr \(minutes) min"
    }
}
