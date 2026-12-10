import SwiftUI
import Charts

struct WorkoutChartView: View {
    private enum HistoryRange: String, CaseIterable, Identifiable {
        case month = "1M", quarter = "3M", all = "All"
        var id: String { rawValue }
    }
    @ObservedObject private var exerciseService: ExerciseService
    @State private var range = HistoryRange.month
    private let exerciseName: String

    init(_ exerciseName: String) {
        self.exerciseName = exerciseName
        self.exerciseService = Container.shared.resolve(ExerciseService.self)
    }

    private func chartRange(firstSession: Date?) -> ClosedRange<Date> {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let start: Date
        if range == .all, let firstSession {
            start = calendar.date(byAdding: .day, value: -1, to: firstSession) ?? firstSession
        } else {
            start = calendar.date(byAdding: .day, value: range == .quarter ? -90 : -30, to: end) ?? today
        }
        return min(start, today)...end
    }

    var body: some View {
        // ExerciseService already maintains newest-first order.
        let history = exerciseService.exercises.reversed().filter {
            $0.name == exerciseName && $0.type == .strength && !$0.orderedStrengthSets.isEmpty
        }
        let dateRange = chartRange(firstSession: history.first?.date)
        let visibleHistory = history.filter { dateRange.contains($0.date) }

        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Progress").font(.headline)
                    Spacer()
                    rangePicker.frame(width: 170)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Progress").font(.headline)
                    rangePicker
                }
            }
            if history.count < 2 {
                VStack(spacing: 10) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                    Text("Your progress starts here").font(.subheadline.bold())
                    Text("Log \(exerciseName) again to compare sessions.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .accessibilityIdentifier("workoutDetail.chartEmptyState")
            } else if visibleHistory.isEmpty {
                Text("No sessions in this period. Choose All to see your history.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 30)
            } else {
                HStack {
                    Text("Top weight per session")
                    Spacer()
                    Text("lb")
                }
                .font(.caption).foregroundStyle(.secondary)
                Chart(visibleHistory, id: \.id) { exercise in
                    let maxWeight = exercise.maxWeight
                    AreaMark(x: .value("Date", exercise.date), y: .value("Weight", maxWeight))
                        .foregroundStyle(LinearGradient(colors: [Color.accentColor.opacity(0.16), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Date", exercise.date), y: .value("Weight", maxWeight))
                        .foregroundStyle(Color.accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("Date", exercise.date), y: .value("Weight", maxWeight))
                        .foregroundStyle(Color.accentColor).symbolSize(32)
                        .accessibilityLabel(exercise.date.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue("\(maxWeight.workoutWeightText) pounds")
                }
                .chartXScale(domain: dateRange)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(.secondary.opacity(0.1))
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine().foregroundStyle(.secondary.opacity(0.14))
                        AxisValueLabel()
                    }
                }
                .frame(height: 180)
                .accessibilityIdentifier("workoutDetail.progressChart")
            }
        }
        .padding(18)
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius)
    }

    private var rangePicker: some View {
        Picker("History range", selection: $range) {
            ForEach(HistoryRange.allCases) { range in Text(range.rawValue).tag(range) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("workoutDetail.historyRange")
    }
}
