import Foundation
import RhythmCore
import SwiftUI

struct WeeklyReviewsView: View {
    let store: HealthStore
    let program: Program?
    let date: Date

    @State private var reviews: [WeeklyReview] = []
    @State private var selection: String?
    @State private var error: String?

    private var latest: WeeklyReviewWeek { .latestCompleted(asOf: date) }

    private var visibleReview: WeeklyReview? {
        let key = selection ?? latest.key
        return reviews.first { $0.weekKey == key }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if !reviews.isEmpty {
                archiveMenu
            }

            if let review = visibleReview {
                artifact(review)
            } else {
                JournalCard {
                    Text("No Weekly Reviews yet.")
                        .font(.headline)
                    Text("Your first review is available after a completed Monday–Sunday week.")
                        .foregroundStyle(.secondary)
                }
            }

            if selection == nil, let program, program.isReadyToAdvance(on: date) {
                ProgramProgressionView(store: store, program: program, date: date)
            }

            if let error {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .task {
            do {
                for try await update in store.weeklyReviewUpdates() {
                    reviews = update
                }
            } catch is CancellationError {
            } catch {
                self.error = "Weekly Reviews couldn’t load."
            }
        }
    }

    private var archiveMenu: some View {
        HStack {
            Menu {
                Button("Latest completed week") { selection = nil }
                ForEach(reviews) { review in
                    Button(dateTitle(for: review.week)) { selection = review.weekKey }
                }
            } label: {
                Label("Weekly Review Archive", systemImage: "archivebox")
            }
            .accessibilityIdentifier("weekly-review-archive")
            Spacer()
        }
    }

    private func artifact(_ review: WeeklyReview) -> some View {
        JournalCard {
            Text(dateTitle(for: review.week))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(review.headline)
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("weekly-review-headline")
            if let origin = review.origin {
                Text("Generated on \(origin.title)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !review.highlights.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Highlights").font(.headline)
                    ForEach(Array(review.highlights.enumerated()), id: \.offset) { _, highlight in
                        Text(highlight)
                    }
                }
                .padding(.top, 7)
            }

            section("Slip reflection", review.slipReflection)
            section("Next week", review.nextWeekFocus)
            section("Phase readiness", review.phaseReadinessNote)
        }
    }

    @ViewBuilder private func section(_ title: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text)
            }
            .padding(.top, 7)
        }
    }

    private func dateTitle(for week: WeeklyReviewWeek) -> String {
        let sunday = Calendar.current.date(byAdding: .day, value: -1, to: week.end) ?? week.start
        return Date.IntervalFormatStyle().month(.abbreviated).day().year().format(week.start..<sunday)
    }
}
