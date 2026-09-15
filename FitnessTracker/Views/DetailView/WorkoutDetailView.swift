import SwiftUI

struct WorkoutDetailView: View {
    let exercise: Exercise
    private let exerciseService: any ExerciseServing
    private let healthKitManager: any HealthKitManaging
    @State private var isEditing = false
    @State private var editViewModel: SetLoggingViewModel?

    init(
        exercise: Exercise,
        exerciseService: any ExerciseServing = Container.shared.resolve(ExerciseService.self),
        healthKitManager: any HealthKitManaging = Container.shared.resolve(HealthKitManager.self)
    ) {
        self.exercise = exercise
        self.exerciseService = exerciseService
        self.healthKitManager = healthKitManager
    }

    var body: some View {
        ZStack {
            SkeuomorphicScreenBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(exercise.name)
                            .font(.largeTitle.bold())
                            .fixedSize(horizontal: false, vertical: true)
                        Text(exercise.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)

                    if exercise.type == .strength {
                        let sets = exercise.orderedStrengthSets
                        HStack(spacing: 0) {
                            metric("\(sets.count)", label: "sets")
                            Divider().frame(height: 32)
                            metric("\(sets.reduce(0) { $0 + $1.reps })", label: "reps")
                            Divider().frame(height: 32)
                            metric(sets.reduce(0.0) { $0 + $1.weightInLbs * Double($1.reps) }.workoutWeightText, label: "lb volume")
                        }
                        .padding(.vertical, 16)
                        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)

                        VStack(alignment: .leading, spacing: 0) {
                            Text("Recorded sets")
                                .font(.headline)
                                .padding(.bottom, 16)
                            HStack {
                                Text("SET").frame(maxWidth: .infinity, alignment: .leading)
                                Text("WEIGHT").frame(maxWidth: .infinity, alignment: .trailing)
                                Text("REPS").frame(width: 64, alignment: .trailing)
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 6)
                            ForEach(sets.indices, id: \.self) { index in
                                Divider().overlay(Color.primary.opacity(0.04))
                                StrengthSetView(weight: sets[index].weightInLbs, repCount: sets[index].reps, setIndexber: index + 1)
                            }
                            if sets.isEmpty {
                                Text("No sets recorded")
                                    .foregroundStyle(.secondary)
                                    .padding(.vertical, 16)
                            }
                        }
                        .padding(18)
                        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius)

                        WorkoutChartView(exercise.name)
                    } else {
                        HStack(spacing: 0) {
                            metric("\((exercise.durationInSeconds ?? 0) / 60)", label: "minutes")
                            if let distance = exercise.distanceInMiles {
                                Divider().frame(height: 32)
                                metric(distance.workoutWeightText, label: "miles")
                            }
                            if let heartRate = exercise.averageHeartRate {
                                Divider().frame(height: 32)
                                metric("\(heartRate)", label: "avg bpm")
                            }
                        }
                        .padding(.vertical, 20)
                        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
                    }

                    if let notes = exercise.notes, !notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes").font(.headline)
                            Text(notes).font(.body).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
                    }
                }
                .padding(.horizontal, FormLayoutMetrics.screenMargin)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbar {
            if exercise.type == .strength {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Edit") {
                        editViewModel = SetLoggingViewModel(mode: .edit(exercise: exercise), exerciseService: exerciseService, healthKitManager: healthKitManager)
                        isEditing = true
                    }
                    .accessibilityIdentifier("workoutDetail.editButton")
                }
            }
        }
        .navigationDestination(isPresented: $isEditing) {
            if let editViewModel { SetLoggingView(viewModel: editViewModel) }
        }
    }

    private func metric(_ value: String, label: String) -> some View {
        VStack(spacing: 5) {
            Text(value).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

struct StrengthSetView: View {
    let weight: Double
    let repCount: Int
    let setIndexber: Int

    var body: some View {
        HStack(spacing: 12) {
            Text("\(setIndexber)")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(weight == 0 ? "Bodyweight" : "\(weight.workoutWeightText) lb")
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text("\(repCount)")
                .frame(width: 64, alignment: .trailing)
        }
        .font(.body.weight(.medium))
        .monospacedDigit()
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Set \(setIndexber), \(weight == 0 ? "bodyweight" : "\(weight.workoutWeightText) pounds"), \(repCount) reps")
        .accessibilityIdentifier("workoutDetail.setRow.\(setIndexber).\(weight.workoutWeightText)x\(repCount)")
    }
}
