//
//  WidgetDataWriter.swift
//  Habit Tracker
//

import Foundation
import CoreData

enum WidgetDataWriter {

    /// Writes:
    /// 1) habits_index.json (for widget picker)
    /// 2) today_<habitID>.json per habit (today summary + days grid)
    /// 3) widget_snapshot.json fallback
    static func writeSnapshot(dayCount: Int = 60, in context: NSManagedObjectContext, directory: URL? = nil) {

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let start = cal.date(byAdding: .day, value: -(dayCount - 1), to: today) ?? today
        let endExclusive = cal.date(byAdding: .day, value: 7, to: today) ?? today

        // yyyy-MM-dd key
        let fmt = DateFormatter()
        fmt.calendar = cal
        fmt.locale = .current
        fmt.timeZone = .current
        fmt.dateFormat = "yyyy-MM-dd"

        func dayKey(_ d: Date) -> String { fmt.string(from: cal.startOfDay(for: d)) }
        let todayKey = dayKey(today)

        // Fetch habits
        let habitReq = NSFetchRequest<NSManagedObject>(entityName: "Habit")
        let habits: [NSManagedObject]
        do { habits = try context.fetch(habitReq) }
        catch { return } // Keep the last valid cache on fetch failure.

        // Fetch completions in range [start, endExclusive)
        let compReq = NSFetchRequest<NSManagedObject>(entityName: "HabitCompletion")
        compReq.predicate = NSPredicate(format: "date >= %@ AND date < %@", start as NSDate, endExclusive as NSDate)
        let completions: [NSManagedObject]
        do { completions = try context.fetch(compReq) }
        catch { return }

        // Map: habitID -> [dateKey: isComplete]
        var completeByHabitAndDay: [String: [String: Bool]] = [:]

        // Map: habitID -> today's completion object (for totals)
        var todayCompletionByHabitID: [String: NSManagedObject] = [:]

        for c in completions {
            guard
                let date = c.value(forKey: "date") as? Date,
                let habitObj = c.value(forKey: "habit") as? NSManagedObject
            else { continue }

            // ✅ IMPORTANT: use stable HabitID (same as WidgetCacheWriter + widget picker)
            let hid = HabitID.stableString(for: habitObj.objectID)

            let dk = dayKey(date)
            let isComplete = (c.value(forKey: "isComplete") as? Bool) ?? false

            completeByHabitAndDay[hid, default: [:]][dk] = isComplete

            if dk == todayKey {
                todayCompletionByHabitID[hid] = c
            }
        }

        // 1) Write habits index for picker
        let stubs: [WidgetHabitStub] = habits.map { h in
            let hid = HabitID.stableString(for: h.objectID)
            let name = (h.value(forKey: "name") as? String) ?? "Habit"
            return WidgetHabitStub(id: hid, name: name, colorHex: nil)
        }

        let index = WidgetHabitsIndexPayload(updatedAt: Date(), habits: stubs)
        var payloads: [WidgetHabitTodayPayload] = []

        // 2) Write per-habit payload
        for h in habits {
            let hid = HabitID.stableString(for: h.objectID)
            let habitName = (h.value(forKey: "name") as? String) ?? "Habit"

            let map = completeByHabitAndDay[hid] ?? [:]

            // Days: oldest -> newest, last is today
            var days: [WidgetDay] = (0..<dayCount).map { i in
                let d = cal.date(byAdding: .day, value: i - (dayCount - 1), to: today) ?? today
                let dk = dayKey(d)
                return WidgetDay(dateKey: dk, isComplete: map[dk] ?? false)
            }

            for offset in 1...6 {
                let date = cal.date(byAdding: .day, value: offset, to: today) ?? today
                let key = dayKey(date)
                if map[key] == true { days.append(WidgetDay(dateKey: key, isComplete: true)) }
            }

            // Today totals from today's HabitCompletion (if any)
            let c = todayCompletionByHabitID[hid]
            let totalRequired = (c?.value(forKey: "totalRequired") as? NSNumber)?.intValue ?? 0
            let completedRequired = (c?.value(forKey: "completedRequired") as? NSNumber)?.intValue ?? 0
            let isComplete = map[todayKey] ?? false

            let payload = WidgetHabitTodayPayload(
                updatedAt: Date(),
                habitID: hid,
                habitName: habitName,
                totalRequired: totalRequired,
                completedRequired: completedRequired,
                isComplete: isComplete,
                days: days
            )

            payloads.append(payload)
        }

        // 3) Snapshot fallback (all habits complete on that day)
        let totalHabits = habits.count
        var overallDays: [WidgetDay] = (0..<dayCount).map { i in
            let d = cal.date(byAdding: .day, value: i - (dayCount - 1), to: today) ?? today
            let dk = dayKey(d)

            guard totalHabits > 0 else { return WidgetDay(dateKey: dk, isComplete: false) }

            let allDone = habits.allSatisfy { h in
                let hid = HabitID.stableString(for: h.objectID)
                return (completeByHabitAndDay[hid]?[dk] ?? false) == true
            }
            return WidgetDay(dateKey: dk, isComplete: allDone)
        }

        for offset in 1...6 where totalHabits > 0 {
            let date = cal.date(byAdding: .day, value: offset, to: today) ?? today
            let key = dayKey(date)
            if habits.allSatisfy({ completeByHabitAndDay[HabitID.stableString(for: $0.objectID)]?[key] == true }) {
                overallDays.append(WidgetDay(dateKey: key, isComplete: true))
            }
        }

        let completeHabitsToday = habits.filter { h in
            let hid = HabitID.stableString(for: h.objectID)
            return (completeByHabitAndDay[hid]?[todayKey] ?? false) == true
        }.count

        let snapshot = WidgetSnapshot(
            updatedAt: Date(),
            days: overallDays,
            totalHabits: totalHabits,
            completeHabits: completeHabitsToday
        )

        WidgetSharedStore.publish(index: index, today: payloads, snapshot: snapshot, directory: directory)
    }
}

