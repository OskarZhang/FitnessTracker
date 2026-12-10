import SwiftUI

struct WeeklyProgressView: View {
    let trainingDays: Set<Date>
    let toolbarEdge: HorizontalEdge?

    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleWeek = 0

    var body: some View {
        let today = Date.now
        let start = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        // Keep the page offsets stable while swiping, including weeks without workouts.
        let oldestStart = calendar.dateInterval(of: .weekOfYear, for: trainingDays.min() ?? start)?.start ?? start
        let historyWeeks = calendar.dateComponents([.weekOfYear], from: oldestStart, to: start).weekOfYear ?? 0
        let firstWeek = -max(52, historyWeeks)

        ScrollViewReader { pager in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(firstWeek...0, id: \.self) { offset in
                        WeekCardView(
                            weekStartDate: calendar.date(byAdding: .weekOfYear, value: offset, to: start) ?? start,
                            weekOffset: offset,
                            trainingDays: trainingDays
                        )
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("home.weekCard.\(offset)")
                        .accessibilityActions {
                            if offset > firstWeek {
                                Button("Previous week") { showWeek(offset - 1, in: pager) }
                            }
                            if offset < 0 {
                                Button("Next week") { showWeek(offset + 1, in: pager) }
                            }
                        }
                        // Like the workout rows, use the sidebar itself as the margin on its edge.
                        .padding(.leading, toolbarEdge == .leading ? 0 : FormLayoutMetrics.screenMargin)
                        .padding(.trailing, toolbarEdge == .trailing ? 0 : FormLayoutMetrics.screenMargin)
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                        .containerRelativeFrame(.horizontal)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .defaultScrollAnchor(.trailing, for: .initialOffset)
            // Remember only the settled page for resizing. iOS owns the entire swipe.
            .onScrollPhaseChange { _, phase, context in
                let geometry = context.geometry
                guard phase == .idle, geometry.contentSize.width > 0 else { return }
                let pageWidth = geometry.contentSize.width / CGFloat(1 - firstWeek)
                visibleWeek = firstWeek + Int(geometry.visibleRect.midX / pageWidth)
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { _, _ in
                pager.scrollTo(visibleWeek, anchor: .center)
            }
            // Draw the shadow outside the scroll clip when a card reaches the sidebar.
            .formShadow(elevation: .raised)
            .accessibilityIdentifier("home.weekPager")
        }
    }

    private func showWeek(_ offset: Int, in pager: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : .default) {
            pager.scrollTo(offset, anchor: .center)
        }
    }
}

private struct WeekCardView: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    let weekStartDate: Date
    let weekOffset: Int
    let trainingDays: Set<Date>

    private var dayDates: [Date] {
        (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStartDate) }
    }

    private var title: String {
        switch weekOffset {
        case 0: "This week"
        case -1: "Last week"
        default: "Training week"
        }
    }

    private func dateRange(endingOn lastDay: Date) -> String {
        let range = weekStartDate..<lastDay
        if calendar.isDate(weekStartDate, equalTo: .now, toGranularity: .year) {
            return range.formatted(.interval.month(.abbreviated).day())
        }
        return range.formatted(.interval.year().month(.abbreviated).day())
    }

    var body: some View {
        let dayDates = self.dayDates
        let activeDayCount = dayDates.filter { trainingDays.contains(calendar.startOfDay(for: $0)) }.count

        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text("\(activeDayCount) training \(activeDayCount == 1 ? "day" : "days") · \(dateRange(endingOn: dayDates.last ?? weekStartDate))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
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
                                    .foregroundStyle(HomeFormHardware.accentForeground(for: colorScheme))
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
        .homeHardwarePanel(cornerRadius: FormLayoutMetrics.heroCornerRadius, shadowElevation: nil)
    }
}

#Preview { WeeklyProgressView(trainingDays: [], toolbarEdge: nil) }
