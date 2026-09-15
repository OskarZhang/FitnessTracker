import SwiftUI
import SwiftData
import Combine

class SearchContext: ObservableObject {

    @Published var searchText: String = ""
    @Published var debouncedSearchText: String = ""

    init() {
        $searchText
            .debounce(for: .seconds(0.3), scheduler: RunLoop.main)
            .assign(to: &$debouncedSearchText)
    }
}

struct ExercisesListView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @StateObject private var exerciseService: ExerciseService = Container.shared.resolve(ExerciseService.self)
    @StateObject private var healthKitManager: HealthKitManager = Container.shared.resolve(HealthKitManager.self)
    
    @State private var isAddingWorkout = false
    @State private var isShowingSettings = false
    @State private var hasAutoRestoredPendingSession = false
    @State private var navigationPath: [NavigationTarget] = []

    @StateObject var searchContext = SearchContext()
    
    @State var groupedExercises: [ExerciseDayGroup] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ZStack {
                SkeuomorphicScreenBackground()

                VStack(spacing: 0) {
                    if exerciseService.exercises.isEmpty {
                        ScrollView {
                            VStack(spacing: 0) {
                                HomeInstrumentHeader {
                                    isShowingSettings = true
                                }
                                    .padding(.horizontal, FormLayoutMetrics.screenMargin)
                                    .padding(.top, 10)

                                EmptyExercisesStateView {
                                    SetLoggingSessionStore.clearRestoreRequest()
                                    isAddingWorkout = true
                                }
                            }
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .scrollIndicators(.hidden)
                    } else {
                        List {
                            Section {
                                HomeInstrumentHeader {
                                    isShowingSettings = true
                                }
                                    .padding(.horizontal, FormLayoutMetrics.screenMargin)
                                    .padding(.top, 10)

                                WeeklyProgressView()
                                    .padding(.top, 12)
                                    .padding(.bottom, 16)
                            }
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                            .listRowSeparator(.hidden)
                            ForEach(groupedExercises) { group in
                                Section(header:
                                    HomeWorkoutDayHeader(title: group.date.customFormatted)
                                ) {
                                    ForEach(group.workouts) { workout in
                                        WorkoutDurationHeaderView(workout: workout)

                                        ForEach(workout.exercises) { exercise in
                                            HomeWorkoutNavigationLink(exercise: exercise)
                                            .listRowInsets(
                                                EdgeInsets(
                                                    top: 5,
                                                    leading: 0,
                                                    bottom: 7,
                                                    trailing: 0
                                                )
                                            )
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
                .tint(HomeFormHardware.accent)
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    AddExerciseButton(isAddingWorkout: $isAddingWorkout)
                }
                .padding(.horizontal, FormLayoutMetrics.screenMargin)
                .frame(height: 84)
            }
            .navigationDestination(for: NavigationTarget.self) { target in
                switch target {
                case let .workoutDetail(id):
                    if let exercise = exercise(withID: id) {
                        WorkoutDetailView(exercise: exercise)
                    } else {
                        Text("Workout not found")
                    }
                case let .workoutEdit(id):
                    if let exercise = exercise(withID: id), exercise.type == .strength {
                        SetLoggingView(
                            viewModel: SetLoggingViewModel(
                                mode: .edit(exercise: exercise),
                                exerciseService: exerciseService,
                                healthKitManager: healthKitManager
                            )
                        )
                    } else if let exercise = exercise(withID: id) {
                        WorkoutDetailView(exercise: exercise)
                    } else {
                        Text("Workout not found")
                    }
                }
            }
        }
        .sheet(isPresented: $isAddingWorkout) {
            AddWorkoutView(
                isPresented: $isAddingWorkout,
                exerciseService: exerciseService,
                healthKitManager: healthKitManager
            )
            .dynamicTypeSize(dynamicTypeSize)
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView()
                .dynamicTypeSize(dynamicTypeSize)
        }
        .onChange(of: exerciseService.exercises) { _, _ in
            fetchGroupedExercises()
        }
        .onChange(of: searchContext.debouncedSearchText) { _, _ in
            fetchGroupedExercises()
        }
        .onAppear {
            fetchGroupedExercises()
            if !hasAutoRestoredPendingSession, SetLoggingSessionStore.shouldRestoreOnNextLaunch {
                isAddingWorkout = true
                hasAutoRestoredPendingSession = true
            }
        }
        .onOpenURL { url in
            handleDeepLink(url: url)
        }
    }
    
    private func fetchGroupedExercises() {
        groupedExercises = exerciseService.groupedWorkoutSessions(query: searchContext.debouncedSearchText.lowercased())
    }

    private func deleteWorkouts(workout: ExerciseWorkoutGroup, offsets: IndexSet) {
        withAnimation {
            var idSet = Set<UUID>()
            for index in offsets {
                guard index < workout.exercises.count else {
                    fatalError("Something in the index is seriously off")
                }
                let exercise = workout.exercises[index]
                idSet.insert(exercise.id)
            }
            exerciseService.removeExerciseBulk(idSet: idSet)
        }
    }

    private func exercise(withID id: UUID) -> Exercise? {
        exerciseService.exercises.first { $0.id == id }
    }

    private func latestExerciseID() -> UUID? {
        exerciseService.exercises.first?.id
    }

    private func handleDeepLink(url: URL) {
        guard let target = DeepLinkTarget(url: url, latestExerciseID: latestExerciseID()) else {
            return
        }

        isAddingWorkout = false
        isShowingSettings = false

        switch target {
        case .home:
            navigationPath.removeAll()
        case .addWorkout:
            SetLoggingSessionStore.clearRestoreRequest()
            navigationPath.removeAll()
            isAddingWorkout = true
        case .settings:
            navigationPath.removeAll()
            isShowingSettings = true
        case let .workoutDetail(id):
            navigationPath = [.workoutDetail(id)]
        case let .workoutEdit(id):
            navigationPath = [.workoutEdit(id)]
        }
    }
}

/// Keep native list navigation and cancellation while making touch-down
/// feedback explicit: value-based links do not forward it to ButtonStyle.
private struct HomeWorkoutNavigationLink: View {
    let exercise: Exercise
    @State private var isPressed = false

    var body: some View {
        NavigationLink(value: NavigationTarget.workoutDetail(exercise.id)) {
            WorkoutRowView(exercise: exercise)
                .modifier(HomeWorkoutRowPressStyle(isPressed: isPressed))
                .background {
                    HomeWorkoutRowPressObserver { isPressed = $0 }
                }
        }
        .accessibilityIdentifier("home.workoutRow.\(exercise.name)")
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }
}

private enum NavigationTarget: Hashable {
    case workoutDetail(UUID)
    case workoutEdit(UUID)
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
                        .fill(HomeFormHardware.recessed(for: colorScheme))
                }
                .overlay {
                    Circle()
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    HomeFormHardware.lowEdge(for: colorScheme),
                                    HomeFormHardware.aluminumEdge(for: colorScheme),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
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

private struct HomeInstrumentHeader: View {
    let onSettings: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Workout Log")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.primary)
                Text(Date().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
            }
            .buttonStyle(SkeuomorphicButtonStyle(kind: .circular))
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("home.settingsButton")
        }
        .padding(.vertical, 8)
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
