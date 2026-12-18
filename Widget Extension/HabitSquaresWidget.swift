//
//  HabitSquaresWidget.swift
//  Habit Tracker WidgetExtension
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Provider

struct HabitSquaresProvider: AppIntentTimelineProvider {

    func placeholder(in context: Context) -> HabitSquaresEntry {
        let config = HabitWidgetConfigurationIntent()
        let result = loadWidgetData(for: config)
        return HabitSquaresEntry(
            date: .now,
            configuration: config,
            snapshot: result.snapshot,
            selectedHabitPayload: result.payload
        )
    }

    func snapshot(for configuration: HabitWidgetConfigurationIntent, in context: Context) async -> HabitSquaresEntry {
        let result = loadWidgetData(for: configuration)
        return HabitSquaresEntry(
            date: .now,
            configuration: configuration,
            snapshot: result.snapshot,
            selectedHabitPayload: result.payload
        )
    }

    func timeline(for configuration: HabitWidgetConfigurationIntent, in context: Context) async -> Timeline<HabitSquaresEntry> {
        let result = loadWidgetData(for: configuration)
        let entry = HabitSquaresEntry(
            date: .now,
            configuration: configuration,
            snapshot: result.snapshot,
            selectedHabitPayload: result.payload
        )

        let midnight = Calendar.current.date(byAdding: .day, value: 1,
            to: Calendar.current.startOfDay(for: entry.date)) ?? entry.date.addingTimeInterval(86400)
        var nextSnapshot = result.snapshot
        nextSnapshot.completeHabits = 0
        let midnightEntry = HabitSquaresEntry(date: midnight, configuration: configuration,
            snapshot: nextSnapshot, selectedHabitPayload: nil)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(15 * 60)
        return Timeline(entries: [entry, midnightEntry], policy: .after(next))
    }

    // MARK: Snapshot loader

    private func loadWidgetData(
        for configuration: HabitWidgetConfigurationIntent
    ) -> (snapshot: WidgetSnapshot, payload: WidgetHabitTodayPayload?) {

        if let selectedHabitID = configuration.habit?.id {
            guard let payload = WidgetSharedStore.readToday(habitID: selectedHabitID) else {
                // A removed/unavailable selected habit must not show another habit's data.
                return (WidgetSnapshotStore.placeholder(dayCount: 60), nil)
            }
            let summary = WidgetSharedStore.currentSummary(payload)
            let snapshot = WidgetSnapshot(
                updatedAt: payload.updatedAt,
                days: payload.days,
                totalHabits: 1,
                completeHabits: summary?.isComplete == true ? 1 : 0
            )
            // Retain cached history across midnight, without claiming yesterday is "Done" today.
            return (snapshot, summary)
        }

        if let snap = WidgetSharedStore.readSnapshot() {
            var current = snap
            if !Calendar.current.isDate(snap.updatedAt, inSameDayAs: .now) {
                current.completeHabits = 0
            }
            return (current, nil)
        }

        return (WidgetSnapshotStore.placeholder(dayCount: 60), nil)
    }
}

// MARK: - Entry

struct HabitSquaresEntry: TimelineEntry {
    let date: Date
    let configuration: HabitWidgetConfigurationIntent
    let snapshot: WidgetSnapshot
    let selectedHabitPayload: WidgetHabitTodayPayload?
}

// MARK: - Widget

struct HabitSquaresWidget: Widget {
    let kind = "HabitSquaresWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: HabitWidgetConfigurationIntent.self,
            provider: HabitSquaresProvider()
            ) { entry in
                ZStack {
                    HabitSquaresWidgetView(entry: entry)

#if DEBUG
VStack {
    Spacer()
    HStack {
        Spacer()
        Text(entry.snapshot.updatedAt, style: .time)
            .font(.caption2)
            .opacity(0.6)
            .padding(.trailing, 20)
            .padding(.bottom, 1)
    }
}
#endif
                }
            }
            
        
        .configurationDisplayName("HabitSquares")
        .description("Your recent completions at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

// MARK: - Grid Layout

struct WidgetGridLayout {
    let count: Int
    let columns: Int
    let rows: Int
    let square: CGFloat
    let spacing: CGFloat
    let corner: CGFloat

    static func pick(for family: WidgetFamily, in size: CGSize) -> WidgetGridLayout {

        let spacing: CGFloat = 4
        let corner: CGFloat = 4

        func layout(count: Int, cols: Int, rows: Int) -> WidgetGridLayout {
            let totalWSpacing = spacing * CGFloat(max(cols - 1, 0))
            let totalHSpacing = spacing * CGFloat(max(rows - 1, 0))

            let sqW = (size.width - totalWSpacing) / CGFloat(cols)
            let sqH = (size.height - totalHSpacing) / CGFloat(rows)
            let square = floor(min(sqW, sqH))

            return WidgetGridLayout(
                count: count,
                columns: cols,
                rows: rows,
                square: max(1, square),
                spacing: spacing,
                corner: corner
            )
        }

        if family == .systemSmall {
            return layout(count: 30, cols: 6, rows: 5)
        } else {
            return layout(count: 60, cols: 15, rows: 4)
        }
    }
}
