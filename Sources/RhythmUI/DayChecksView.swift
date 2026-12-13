import Foundation
import RhythmCore
import SwiftUI

struct DayChecksCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let checks: DayChecks
    let asOf: Date
    let onBackfillDinner: (() -> Void)?

    var body: some View {
        JournalCard {
            Text("Day Checks")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            HStack(alignment: .top, spacing: 10) {
                intakeTile
                fastingTile
                portionTile
            }

            if checks.needsFastingBackfillCue(asOf: asOf), let onBackfillDinner {
                HStack(spacing: 8) {
                    if let window = checks.fastingWindow, window.isCapped(asOf: asOf) {
                        Text("Fast capped at 18h.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button("Missing dinner?", action: onBackfillDinner)
                        .font(.caption.weight(.medium))
                        .accessibilityIdentifier("fasting-backfill")
                }
                .padding(.top, 2)
            }
        }
        .accessibilityIdentifier("day-checks-card")
    }

    private var intakeTile: some View {
        checkTile(
            title: "Intakes",
            value: "\(checks.intakeCount)",
            status: intakeStatusText,
            detail: "\(checks.targets.minIntakesPerDay) to \(checks.targets.maxIntakesPerDay)",
            tint: intakeTint,
            identifier: "day-check-intakes"
        )
    }

    private var fastingTile: some View {
        checkTile(
            title: "Fast",
            value: fastingValueText,
            status: fastingStatusText,
            detail: "\(checks.targets.fastingPassHours)h / \(checks.targets.fastingStretchHours)h stretch",
            tint: fastingTint,
            identifier: "day-check-fasting"
        )
    }

    private var portionTile: some View {
        checkTile(
            title: "Portions",
            value: portionValueText,
            status: portionStatusText,
            detail: "No larger",
            tint: portionTint,
            identifier: "day-check-portions"
        )
    }

    private func checkTile(
        title: String,
        value: String,
        status: String,
        detail: String,
        tint: Color,
        identifier: String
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
            Text(status)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private var intakeStatusText: String {
        switch checks.intakeCheck {
        case .unlogged: "Unlogged"
        case .under: "Under"
        case .pass: "Pass"
        case .over: "Over"
        }
    }

    private var intakeTint: Color {
        switch checks.intakeCheck {
        case .unlogged: .secondary
        case .under: .orange
        case .pass: JournalPalette.sage(colorScheme)
        case .over: .red
        }
    }

    private var fastingValueText: String {
        guard let window = checks.fastingWindow else { return "--" }
        let formatted = Self.formattedDuration(window.duration(asOf: asOf))
        return window.isCapped(asOf: asOf) ? "\(formatted)+" : formatted
    }

    private var fastingStatusText: String {
        switch checks.fastingCheck {
        case .unlogged: "Unlogged"
        case .pass: checks.reachedFastingStretch ? "Stretch" : "Pass"
        case .fail: "Fail"
        }
    }

    private var fastingTint: Color {
        switch checks.fastingCheck {
        case .unlogged: .secondary
        case .pass: JournalPalette.sage(colorScheme)
        case .fail: .red
        }
    }

    private var portionValueText: String {
        switch checks.portionCheck {
        case .unlogged: "--"
        case .pass: "OK"
        case .fail: "Larger"
        }
    }

    private var portionStatusText: String {
        switch checks.portionCheck {
        case .unlogged: "Unlogged"
        case .pass: "Pass"
        case .fail: "Fail"
        }
    }

    private var portionTint: Color {
        switch checks.portionCheck {
        case .unlogged: .secondary
        case .pass: JournalPalette.sage(colorScheme)
        case .fail: .red
        }
    }

    private static func formattedDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = max(0, Int(interval / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return "\(minutes)m"
        }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }
}
