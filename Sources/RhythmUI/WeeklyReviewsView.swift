import Foundation
import RhythmCore
import SwiftUI

struct WeeklyReviewsView: View {
    let store: HealthStore
    let date: Date

    var body: some View {
        JournalCard {
            Text("No Weekly Reviews yet.")
                .font(.headline)
            Text("Your Weekly Review is calculated from your Monday to Sunday Intakes, Urges, Day Checks, and Movement.")
                .foregroundStyle(.secondary)
        }
    }
}
