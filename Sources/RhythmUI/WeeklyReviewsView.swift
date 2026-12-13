import Foundation
import RhythmCore
import SwiftUI

struct WeeklyReviewsView: View {
    let store: HealthStore
    let date: Date

    @State private var weeks: [WeeklyReviewWeek] = []

    private var currentWeek: WeeklyReviewWeek {
        WeeklyReviewWeek.containing(date)
    }

    private var latestCompletedWeek: WeeklyReviewWeek {
        WeeklyReviewWeek.latestCompleted(asOf: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if weeks.isEmpty {
                JournalCard {
                    Text("No Weekly Reviews yet.")
                        .font(.headline)
                    Text("Your Weekly Review is calculated from your Monday to Sunday Intakes, Urges, Day Checks, and Movement.")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(weeks) { week in
                    NavigationLink {
                        WeeklyReviewDetailView(store: store, week: week, referenceDate: date)
                    } label: {
                        JournalCard {
                            HStack(alignment: .center, spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(Self.weekRangeTitle(for: week))
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    if let subtitle = weekSubtitle(for: week) {
                                        Text(subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("weekly-review-row-\(week.key)")
                }
            }
        }
        .task(id: currentWeek.key) {
            await observeWeeks()
        }
    }

    private func weekSubtitle(for week: WeeklyReviewWeek) -> String? {
        if week.key == currentWeek.key {
            return "This week"
        }
        if week.key == latestCompletedWeek.key {
            return "Last week"
        }
        return nil
    }

    private func observeWeeks() async {
        do {
            for try await update in store.weeklyReviewWeeksUpdates(asOf: date) {
                weeks = update
            }
        } catch is CancellationError {
            return
        } catch {
            weeks = (try? store.weeklyReviewWeeks(asOf: date)) ?? []
        }
    }

    static func weekRangeTitle(for week: WeeklyReviewWeek, calendar: Calendar = .current) -> String {
        let lastDay = max(week.start, week.end.addingTimeInterval(-1))
        let startComponents = calendar.dateComponents([.year, .month], from: week.start)
        let endComponents = calendar.dateComponents([.year, .month], from: lastDay)
        if startComponents.year == endComponents.year && startComponents.month == endComponents.month {
            let startDay = week.start.formatted(.dateTime.day())
            let endPart = lastDay.formatted(.dateTime.day().month(.abbreviated))
            return "\(startDay) to \(endPart)"
        }
        let startPart = week.start.formatted(.dateTime.day().month(.abbreviated))
        let endPart = lastDay.formatted(.dateTime.day().month(.abbreviated))
        return "\(startPart) to \(endPart)"
    }
}

struct WeeklyReviewDetailView: View {
    @Environment(\.colorScheme) private var colorScheme

    let store: HealthStore
    let week: WeeklyReviewWeek
    let referenceDate: Date

    @State private var review: WeeklyReview?

    var body: some View {
        JournalPage {
            if let review {
                dayChecksCard(review)
                fastingCard(review)
                portionsCard(review)
                movementCard(review)
                urgesCard(review)
            } else {
                JournalCard {
                    ProgressView()
                }
            }
        }
        .navigationTitle(WeeklyReviewsView.weekRangeTitle(for: week))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task(id: "\(week.key)-\(Int(referenceDate.timeIntervalSince1970 / 60))") {
            await observeReview()
        }
    }

    private func observeReview() async {
        do {
            for try await update in store.weeklyReviewUpdates(for: week, asOf: referenceDate) {
                review = update
            }
        } catch is CancellationError {
            return
        } catch {
            review = try? store.weeklyReview(for: week, asOf: referenceDate)
        }
    }

    private func dayChecksCard(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text("Day Checks")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 10) {
                summaryTile(
                    title: "Intakes",
                    value: "\(review.intakeCheckDaysPassed)/7",
                    detail: "days passed",
                    tint: JournalPalette.sage(colorScheme)
                )
                summaryTile(
                    title: "Fast",
                    value: "\(review.fastingCheckDaysPassed)/7",
                    detail: "days passed",
                    tint: JournalPalette.sage(colorScheme)
                )
                summaryTile(
                    title: "Portions",
                    value: "\(review.portionCheckDaysPassed)/7",
                    detail: "days passed",
                    tint: JournalPalette.sage(colorScheme)
                )
            }

            Divider()
                .padding(.vertical, 2)

            if review.loggedDaysCount > 0 {
                HStack {
                    Text("Average Intakes per day")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(review.averageIntakesPerDay.formatted(.number.precision(.fractionLength(1))))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                }
                Text("\(review.totalIntakes) Intakes across \(review.loggedDaysCount) logged \(review.loggedDaysCount == 1 ? "day" : "days")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("No Intakes logged this week.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("weekly-review-day-checks")
    }

    private func fastingCard(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text("Fasting Windows")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 8) {
                ForEach(review.dailyFasting) { entry in
                    HStack {
                        Text(entry.day.formatted(.dateTime.weekday(.abbreviated).day()))
                            .font(.subheadline)
                            .frame(width: 72, alignment: .leading)
                        Spacer()
                        Text(formattedFastingHours(entry))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                        Text(fastingStatusText(entry))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(fastingStatusTint(entry))
                            .frame(width: 66, alignment: .trailing)
                    }
                }
            }
        }
        .accessibilityIdentifier("weekly-review-fasting")
    }

    private func portionsCard(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text("Portion Ratings")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 10) {
                summaryTile(
                    title: "Smaller",
                    value: "\(review.portionRatings.smaller)",
                    detail: "than planned",
                    tint: JournalPalette.sage(colorScheme)
                )
                summaryTile(
                    title: "As planned",
                    value: "\(review.portionRatings.asPlanned)",
                    detail: "on rule",
                    tint: JournalPalette.sage(colorScheme)
                )
                summaryTile(
                    title: "Larger",
                    value: "\(review.portionRatings.larger)",
                    detail: "than planned",
                    tint: review.portionRatings.larger > 0 ? .red : .secondary
                )
            }
        }
        .accessibilityIdentifier("weekly-review-portions")
    }

    private func movementCard(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text("Movement")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 10) {
                summaryTile(
                    title: "Home Workouts",
                    value: "\(review.movement.homeWorkouts) / \(review.movement.homeWorkoutTarget)",
                    detail: "weekly target",
                    tint: review.movement.homeWorkouts >= review.movement.homeWorkoutTarget
                        ? JournalPalette.sage(colorScheme)
                        : .secondary
                )
                summaryTile(
                    title: "Brisk Walks",
                    value: "\(review.movement.briskWalks) / \(review.movement.briskWalkTarget)",
                    detail: "weekly target",
                    tint: review.movement.briskWalks >= review.movement.briskWalkTarget
                        ? JournalPalette.sage(colorScheme)
                        : .secondary
                )
            }
        }
        .accessibilityIdentifier("weekly-review-movement")
    }

    private func urgesCard(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text("Urges")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if review.totalUrges == 0 {
                Text("No Urges logged this week.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ridden out")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(formattedUrgeShare(review))
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(JournalPalette.sage(colorScheme))
                    }
                    Spacer()
                    Text("\(review.urgesRodeItOutCount) of \(review.totalUrges) Urges")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Divider()
                    .padding(.vertical, 2)

                Text("By trigger")
                    .font(.subheadline.weight(.semibold))

                let triggerRows = UrgeTrigger.allCases
                    .map { ($0, review.urgesByTrigger[$0, default: 0]) }
                    .filter { $0.1 > 0 }
                    .sorted { lhs, rhs in
                        lhs.1 != rhs.1 ? lhs.1 > rhs.1 : lhs.0.title < rhs.0.title
                    }

                VStack(spacing: 6) {
                    ForEach(triggerRows, id: \.0) { trigger, count in
                        HStack {
                            Text(trigger.title)
                                .font(.subheadline)
                            Spacer()
                            Text("\(count)")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }

                Divider()
                    .padding(.vertical, 2)

                Text("By hour of day")
                    .font(.subheadline.weight(.semibold))

                urgeHourChart(review.urgesByHour)
            }
        }
        .accessibilityIdentifier("weekly-review-urges")
    }

    private func urgeHourChart(_ counts: [Int]) -> some View {
        let maxCount = max(counts.max() ?? 1, 1)
        let activeHours = counts.enumerated().filter { $0.element > 0 }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<24, id: \.self) { hour in
                    let count = hour < counts.count ? counts[hour] : 0
                    let height: CGFloat = count > 0
                        ? max(8, CGFloat(count) / CGFloat(maxCount) * 48)
                        : 3
                    RoundedRectangle(cornerRadius: 2)
                        .fill(count > 0 ? JournalPalette.sage(colorScheme) : Color.secondary.opacity(0.2))
                        .frame(maxWidth: .infinity)
                        .frame(height: height)
                }
            }
            .frame(height: 52, alignment: .bottom)

            HStack {
                Text("00:00")
                Spacer()
                Text("06:00")
                Spacer()
                Text("12:00")
                Spacer()
                Text("18:00")
                Spacer()
                Text("23:00")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()

            if !activeHours.isEmpty {
                let summary = activeHours
                    .map { "\(String(format: "%02d:00", $0.offset)) (\($0.element))" }
                    .joined(separator: ", ")
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func summaryTile(
        title: String,
        value: String,
        detail: String,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: .rect(cornerRadius: 12))
    }

    private func formattedFastingHours(_ entry: DailyFastingSummary) -> String {
        guard let hours = entry.hours else { return "--" }
        let formatted = hours.formatted(.number.precision(.fractionLength(1)))
        return entry.isCapped ? "\(formatted)h+" : "\(formatted)h"
    }

    private func fastingStatusText(_ entry: DailyFastingSummary) -> String {
        if entry.isLive { return "Live" }
        switch entry.check {
        case .pass: return entry.reachedStretch ? "Stretch" : "Pass"
        case .fail: return "Fail"
        case .unlogged: return "Unlogged"
        }
    }

    private func fastingStatusTint(_ entry: DailyFastingSummary) -> Color {
        switch entry.check {
        case .pass: JournalPalette.sage(colorScheme)
        case .fail: .red
        case .unlogged: .secondary
        }
    }

    private func formattedUrgeShare(_ review: WeeklyReview) -> String {
        guard let share = review.urgesRodeItOutShare else { return "--" }
        return share.formatted(.percent.precision(.fractionLength(0)))
    }
}
