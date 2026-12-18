import SwiftUI
import CoreData

struct HabitHeatmapView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @ObservedObject var habit: Habit

    let compactLayout: Bool

    private let dayCount: Int = 56

    private let cal = Calendar.autoupdatingCurrent
    private let palette = HeatmapPalette()

    private struct CompletionProgress {
        let isComplete: Bool
        let completedRequired: Int
        let totalRequired: Int
    }

    @State private var completionByDay: [Date: CompletionProgress] = [:]

    private func dayKey(_ date: Date) -> Date {
        cal.startOfDay(for: date)
    }

    private var rangeStart: Date {
        let today = dayKey(.now)
        return cal.date(byAdding: .day, value: -(dayCount - 1), to: today)!
    }

    private var tomorrowStart: Date {
        cal.date(byAdding: .day, value: 7, to: dayKey(.now))!
    }

    private var heatmapColumns: [HeatmapWeekColumn] {
        HabitHeatmapBuilder.buildGrid(
            dayCount: dayCount,
            endingAt: .now,
            completedDates: Set(completionByDay.keys),
            calendar: cal
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(habit.name ?? "Habit")
                .font(.headline)
                .lineLimit(1)

            CalendarHeatmapGridView(
                columns: heatmapColumns,
                fillForDate: fillColor(for:),
                compactLayout: compactLayout,
                statusForDate: { date in
                    guard let progress = completionByDay[dayKey(date)] else { return "No recorded completion" }
                    return progress.isComplete ? "Complete" : "\(progress.completedRequired) of \(progress.totalRequired) required reminders complete"
                }
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, compactLayout ? -6 : 0)
        }
        .padding(.leading, compactLayout ? -2 : 0)
        .hsCard()
        .task {
            loadCompletions()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSManagedObjectContextDidSave,
                                                        object: viewContext)) { _ in
            loadCompletions()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            loadCompletions()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            loadCompletions()
        }
        .onChange(of: habit.objectID) { _, _ in
            loadCompletions()
        }
    }

    private func fillColor(for date: Date) -> Color {
        let key = dayKey(date)
        let completion = completionByDay[key]

        if completion?.isComplete == true {
            return .green
        }

        return palette.color(
            base: Color(hex: habit.colorHex ?? "#22C55E"),
            completed: completion.map { Int($0.completedRequired) },
            total: completion.map { Int($0.totalRequired) }
        )
    }

    private func loadCompletions() {
        let req = NSFetchRequest<HabitCompletion>(entityName: "HabitCompletion")
        req.predicate = NSPredicate(
            format: "habit == %@ AND date >= %@ AND date < %@",
            habit,
            rangeStart as NSDate,
            tomorrowStart as NSDate
        )
        req.sortDescriptors = [NSSortDescriptor(key: "date", ascending: true)]

        do {
            let results = try viewContext.fetch(req)
            var dict: [Date: CompletionProgress] = [:]
            dict.reserveCapacity(results.count)

            for completion in results {
                if let date = completion.date {
                    dict[dayKey(date)] = CompletionProgress(
                        isComplete: completion.isComplete,
                        completedRequired: Int(completion.completedRequired),
                        totalRequired: Int(completion.totalRequired)
                    )
                }
            }

            completionByDay = dict
        } catch {
            print("HabitHeatmapView loadCompletions error:", error)
            completionByDay = [:]
        }
    }
}
