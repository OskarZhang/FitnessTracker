import SwiftUI

struct WorkoutDetailView: View {
    let exercise: Exercise
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
                        metrics([
                            ("\(sets.count)", "sets"),
                            ("\(sets.reduce(0) { $0 + $1.reps })", "reps"),
                            (sets.reduce(0.0) { $0 + $1.weightInLbs * Double($1.reps) }.workoutWeightText, "lb volume"),
                        ])

                        VStack(alignment: .leading, spacing: 0) {
                            Text("Recorded sets")
                                .font(.headline)
                                .padding(.bottom, 16)
                            if !dynamicTypeSize.isAccessibilitySize {
                                HStack {
                                    Text("SET").frame(maxWidth: .infinity, alignment: .leading)
                                    Text("WEIGHT").frame(maxWidth: .infinity, alignment: .trailing)
                                    Text("REPS").frame(width: 64, alignment: .trailing)
                                }
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.bottom, 6)
                            }
                            ForEach(sets.indices, id: \.self) { index in
                                Divider().overlay(Color.primary.opacity(0.04))
                                StrengthSetView(weight: sets[index].weightInLbs, repCount: sets[index].reps, setNumber: index + 1)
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
                        metrics(cardioMetrics)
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
                .frame(maxWidth: 760)
                .padding(.horizontal, FormLayoutMetrics.screenMargin)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .navigationTitle("Workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbar {
            if exercise.type == .strength {
                ToolbarItem(placement: .primaryAction) {
                    ExerciseIcon(name: exercise.name, editable: true)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Edit", systemImage: "pencil", action: onEdit)
                        .accessibilityIdentifier("workoutDetail.editButton")
                }
            }
        }
    }

    private var cardioMetrics: [(String, String)] {
        var values = [("\((exercise.durationInSeconds ?? 0) / 60)", "minutes")]
        if let distance = exercise.distanceInMiles {
            values.append((distance.workoutWeightText, "miles"))
        }
        if let heartRate = exercise.averageHeartRate {
            values.append(("\(heartRate)", "avg bpm"))
        }
        return values
    }

    private func metrics(_ values: [(String, String)]) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 16))
            : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            ForEach(values.indices, id: \.self) { index in
                metric(values[index].0, label: values[index].1)
                    .overlay(alignment: .trailing) {
                        if !dynamicTypeSize.isAccessibilitySize, index < values.count - 1 {
                            Divider().frame(height: 32)
                        }
                    }
            }
        }
        .padding(16)
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.cardCornerRadius)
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
    let setNumber: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Set \(setNumber)").foregroundStyle(.secondary)
                    Text(weight == 0 ? "Bodyweight" : "\(weight.workoutWeightText) lb")
                    Text("\(repCount) reps")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 12) {
                    Text("\(setNumber)")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(weight == 0 ? "Bodyweight" : "\(weight.workoutWeightText) lb")
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    Text("\(repCount)")
                        .frame(width: 64, alignment: .trailing)
                }
            }
        }
        .font(.body.weight(.medium))
        .monospacedDigit()
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Set \(setNumber), \(weight == 0 ? "bodyweight" : "\(weight.workoutWeightText) pounds"), \(repCount) reps")
        .accessibilityIdentifier("workoutDetail.setRow.\(setNumber).\(weight.workoutWeightText)x\(repCount)")
    }
}
