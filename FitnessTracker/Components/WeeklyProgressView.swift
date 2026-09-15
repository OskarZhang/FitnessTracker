import SwiftUI

struct WeeklyProgressView: View {
    @State private var weekOffset = 0

    var body: some View {
        WeekCardView(
            weekStartDate: weekStart,
            isCurrentWeek: weekOffset == 0,
            onPrevious: { weekOffset -= 1 },
            onNext: { weekOffset += 1 }
        )
        .padding(.horizontal, FormLayoutMetrics.screenMargin)
    }

    private var weekStart: Date {
        let calendar = Calendar.current
        let date = calendar.date(byAdding: .weekOfYear, value: weekOffset, to: .now)!
        return calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }
}

struct WeekCardView: View {
    @ObservedObject private var exerciseService: ExerciseService
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let weekStartDate: Date
    var isCurrentWeek = true
    var onPrevious: () -> Void = {}
    var onNext: () -> Void = {}
    private let calendar = Calendar.current

    init(
        weekStartDate: Date? = nil,
        exerciseService: ExerciseService = Container.shared.resolve(ExerciseService.self),
        isCurrentWeek: Bool = true,
        onPrevious: @escaping () -> Void = {},
        onNext: @escaping () -> Void = {}
    ) {
        self.weekStartDate = weekStartDate ?? Calendar.current.dateInterval(of: .weekOfYear, for: .now)!.start
        self.exerciseService = exerciseService
        self.isCurrentWeek = isCurrentWeek
        self.onPrevious = onPrevious
        self.onNext = onNext
    }

    private var trainingDays: Set<Date> {
        Set(exerciseService.exercises.map { calendar.startOfDay(for: $0.workoutDayReferenceDate) })
    }

    private var dayDates: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStartDate) }
    }

    private var activeDayCount: Int {
        dayDates.filter { trainingDays.contains(calendar.startOfDay(for: $0)) }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(isCurrentWeek ? "This week" : "Training week")
                        .font(.headline)
                    Text("\(activeDayCount) training \(activeDayCount == 1 ? "day" : "days") · \(weekStartDate.formatted(.dateTime.month(.abbreviated).day()))–\(dayDates.last!.formatted(.dateTime.day()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                weekButton("Previous week", symbol: "chevron.left", action: onPrevious)
                    .accessibilityIdentifier("home.previousWeekButton")
                weekButton("Next week", symbol: "chevron.right", action: onNext)
                    .disabled(isCurrentWeek)
                    .opacity(isCurrentWeek ? 0.3 : 1)
                    .accessibilityIdentifier("home.nextWeekButton")
            }
            HStack(spacing: 5) {
                ForEach(dayDates, id: \.self) { date in
                    let complete = trainingDays.contains(calendar.startOfDay(for: date))
                    let today = calendar.isDateInToday(date)
                    VStack(spacing: 8) {
                        Text(date.formatted(.dateTime.weekday(dynamicTypeSize.isAccessibilitySize ? .narrow : .abbreviated)))
                            .font(.caption2.weight(today ? .bold : .medium))
                            .foregroundStyle(today ? Color.accentColor : .secondary)
                        ZStack {
                            Circle().fill(complete ? Color.accentColor : Color.primary.opacity(0.055))
                            if complete {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.background)
                            } else {
                                Text(date.formatted(.dateTime.day()))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(width: 30, height: 30)
                        .overlay { Circle().strokeBorder(today ? Color.accentColor : .clear, lineWidth: 1).padding(-3) }
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(complete ? "Trained" : "No workout")")
                }
            }
        }
        .padding(16)
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius)
    }

    private func weekButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

#Preview { WeeklyProgressView() }
