import Foundation
import CoreData
import EventKit
import WidgetKit

enum HabitCompletionEngine {
    static let liveSource = "reminders"
    static let historySource = "remindersHistory"

    static let scheduledSource = "remindersScheduled"

    static func syncTodayFromReminders(in context: NSManagedObjectContext,
                                       includeCompleted: Bool = true,
                                       completion: @escaping (Bool) -> Void = { _ in }) {
        guard includeCompleted else { completion(false); return }
        Task { @MainActor in completion(await refreshFromReminders(in: context)) }
    }

    @MainActor
    static func refreshFromReminders(in context: NSManagedObjectContext) async -> Bool {
        let store = EKEventStore()
        guard await requestRemindersAccessIfNeeded(store: store) else { return false }
        let predicate = store.predicateForReminders(in: store.calendars(for: .reminder))
        let fetched: [EKReminder]? = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { continuation.resume(returning: $0) }
        }
        guard let fetched, EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return false }
        do {
            try syncScheduledRecords(in: context, occurrences: fetched.map(ReminderOccurrence.init))
            WidgetRefresh.push(context)
            return true
        } catch {
            print("HabitCompletionEngine: scheduled sync failed: \(error)")
            return false
        }
    }

    static func syncLast365DaysFromReminders(
        in context: NSManagedObjectContext,
        completion: @escaping @MainActor (Bool) -> Void = { _ in }
    ) {
        Task { @MainActor in completion(await refreshFromReminders(in: context)) }
    }

    struct ReminderFamily: Hashable {
        let created: Date
        let calendarID: String
        let title: String
        let notes: String
    }

    struct ReminderOccurrence {
        let keys: Set<String>
        let family: ReminderFamily?
        let recurring: Bool
        let completed: Bool
        let scheduledDate: Date?
        let completionDate: Date?

        init(keys: Set<String>, family: ReminderFamily?, recurring: Bool, completed: Bool,
             scheduledDate: Date?, completionDate: Date?) {
            self.keys = keys; self.family = family; self.recurring = recurring
            self.completed = completed; self.scheduledDate = scheduledDate; self.completionDate = completionDate
        }

        /// Early completion keeps its scheduled day; overdue work counts when performed.
        func creditedDate(calendar: Calendar) -> Date? {
            guard completed, let actual = completionDate else { return scheduledDate ?? completionDate }
            guard let scheduled = scheduledDate else { return actual }
            let scheduledDay = calendar.startOfDay(for: scheduled)
            let actualDay = calendar.startOfDay(for: actual)
            return actualDay.timeIntervalSinceReferenceDate > scheduledDay.timeIntervalSinceReferenceDate
                ? actualDay : scheduledDay
        }

        init(_ reminder: EKReminder) {
            keys = ReminderLinkIdentity.keys(for: reminder)
            family = reminder.creationDate.map {
                ReminderFamily(created: $0, calendarID: reminder.calendar.calendarIdentifier,
                               title: reminder.title ?? "", notes: reminder.notes ?? "")
            }
            recurring = reminder.hasRecurrenceRules
            completed = reminder.isCompleted
            scheduledDate = reminder.dueDateComponents.flatMap { components in
                (components.calendar ?? Calendar.current).date(from: components)
            }
            completionDate = reminder.completionDate
        }
    }

    /// A family is inferred only for app-created reminders with one live recurring anchor
    /// and one linked owner. Titles alone, dates alone and unanchored records never match.
    @MainActor
    static func matchedOccurrences(for link: HabitReminderLink, allLinks: [HabitReminderLink],
                                   occurrences: [ReminderOccurrence]) -> [ReminderOccurrence] {
        let known = ReminderLinkIdentity.storedKeys(link)
        let exact = occurrences.filter { !known.isDisjoint(with: $0.keys) }
        let marker = "Created by HabitSquares for habit: \(link.habit?.name ?? "")"
        let families = Set(exact.filter { $0.recurring && !$0.completed }
            .compactMap(\.family).filter { $0.notes == marker })
        guard families.count == 1, let family = families.first else { return exact }
        let liveAnchors = occurrences.filter { $0.family == family && $0.recurring && !$0.completed }
        let owners = allLinks.filter { candidate in
            let keys = ReminderLinkIdentity.storedKeys(candidate)
            return occurrences.contains { $0.family == family && !keys.isDisjoint(with: $0.keys) }
        }
        guard liveAnchors.count == 1, owners.count == 1 else { return exact }
        return occurrences.filter { !known.isDisjoint(with: $0.keys) || $0.family == family }
    }

    @MainActor
    static func syncScheduledRecords(in context: NSManagedObjectContext,
                                     occurrences: [ReminderOccurrence], now: Date = Date()) throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -364, to: today)!
        let end = calendar.date(byAdding: .day, value: 366, to: today)!
        let allLinks = try context.fetch(HabitReminderLink.fetchRequest())
        for habit in try context.fetch(Habit.fetchRequest()) {
            let links = allLinks.filter { $0.habit == habit && $0.isRequired }
            guard !links.isEmpty else { continue }
            var done: [Date: Set<NSManagedObjectID>] = [:]
            var observed: [Date: Set<NSManagedObjectID>] = [:]
            var movedFrom: [Date: Set<NSManagedObjectID>] = [:]
            for link in links {
                for occurrence in matchedOccurrences(for: link, allLinks: allLinks, occurrences: occurrences) {
                    guard let date = occurrence.creditedDate(calendar: calendar) else { continue }
                    let day = calendar.startOfDay(for: date)
                    guard contains(day, from: start, until: end) else { continue }
                    observed[day, default: []].insert(link.objectID)
                    if occurrence.completed {
                        done[day, default: []].insert(link.objectID)
                        if let scheduled = occurrence.scheduledDate {
                            let oldDay = calendar.startOfDay(for: scheduled)
                            if oldDay != day { movedFrom[oldDay, default: []].insert(link.objectID) }
                        }
                    }
                }
            }
            for day in observed.keys {
                let doneCount = done[day]?.count ?? 0
                let isPast = day.timeIntervalSinceReferenceDate < today.timeIntervalSinceReferenceDate
                // A missing occurrence does not erase a square. Negative evidence must be complete.
                guard doneCount > 0 || (!isPast && observed[day]?.count == links.count) else { continue }
                let existing = try completions(for: habit, day: day, in: context)
                guard existing.count <= 1 else { continue }
                if let row = existing.first {
                    if isPast {
                        // Positive late evidence may promote our own row, but never erase history
                        // or reinterpret a day whose required-reminder count has since changed.
                        guard [liveSource, scheduledSource, historySource].contains(row.source ?? ""),
                              Int(row.totalRequired) == links.count,
                              doneCount > Int(row.completedRequired) else { continue }
                    } else {
                        guard row.source == liveSource || row.source == scheduledSource else { continue }
                        guard observed[day]?.count == links.count else { continue }
                    }
                } else if doneCount == 0 && day != today {
                    continue
                }
                let row = existing.first ?? HabitCompletion(context: context)
                row.id = row.id ?? UUID()
                row.habit = habit
                row.date = day
                row.source = isPast ? (row.source ?? historySource) : (day == today ? liveSource : scheduledSource)
                row.totalRequired = Int16(clamping: links.count)
                row.completedRequired = Int16(clamping: doneCount)
                row.isComplete = doneCount == links.count
            }
            // Reconcile only credits explained by known occurrences moved off their due day.
            // Missing reminders never trigger this, and manual/unknown rows remain protected.
            for (day, moved) in movedFrom where contains(day, from: start, until: end) {
                let remaining = done[day] ?? []
                guard moved.union(remaining).count == links.count else { continue }
                let existing = try completions(for: habit, day: day, in: context)
                guard existing.count == 1, let row = existing.first,
                      [liveSource, scheduledSource, historySource].contains(row.source ?? ""),
                      Int(row.totalRequired) == links.count,
                      remaining.count < Int(row.completedRequired) else { continue }
                row.completedRequired = Int16(clamping: remaining.count)
                row.isComplete = remaining.count == links.count
            }
        }
        if context.hasChanges { try context.save() }
    }

    /// Only an observed, resolvable set of required reminders may update today's live row.
    /// Legacy/manual/seed rows have unknown provenance and are deliberately left intact.
    @MainActor
    static func updateToday(in context: NSManagedObjectContext,
                            reminders: [EKReminder], now: Date = Date()) throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let availableKeys = reminders.reduce(into: Set<String>()) {
            $0.formUnion(ReminderLinkIdentity.keys(for: $1))
        }
        let doneKeys = reminders.reduce(into: Set<String>()) { keys, reminder in
            guard reminder.isCompleted, let completed = reminder.completionDate,
                  contains(completed, from: today, until: tomorrow) else { return }
            keys.formUnion(ReminderLinkIdentity.keys(for: reminder))
        }
        for habit in try context.fetch(Habit.fetchRequest()) {
            let links = try requiredLinks(for: habit, in: context)
            guard !links.isEmpty,
                  links.allSatisfy({ !ReminderLinkIdentity.storedKeys($0).isDisjoint(with: availableKeys) }) else {
                // A missing/deleted/inaccessible reminder is not evidence of incompletion.
                continue
            }
            let existing = try completions(for: habit, day: today, in: context)
            // Preserve duplicates and all pre-existing rows of unknown/manual provenance.
            guard existing.count <= 1,
                  existing.first.map({ $0.source == liveSource }) ?? true else { continue }
            let row = existing.first ?? HabitCompletion(context: context)
            row.id = row.id ?? UUID()
            row.habit = habit
            row.date = today
            row.source = liveSource
            let done = links.filter { !ReminderLinkIdentity.storedKeys($0).isDisjoint(with: doneKeys) }.count
            row.totalRequired = Int16(clamping: links.count)
            row.completedRequired = Int16(clamping: done)
            row.isComplete = done == links.count
        }
        if context.hasChanges { try context.save() }
    }

    /// History is insert-only. Missing EventKit history must never erase stored history,
    /// and today's row belongs exclusively to the live sync, avoiding competing writers.
    @MainActor
    static func backfillHistory(in context: NSManagedObjectContext,
                                doneKeysByDay: [Date: Set<String>], now: Date = Date()) throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: -364, to: today)!
        let habits = try context.fetch(Habit.fetchRequest())
        for habit in habits {
            let links = try requiredLinks(for: habit, in: context)
            guard !links.isEmpty else { continue }
            // Read the window once per habit, rather than issuing hundreds of day fetches
            // on the main context during startup. Retain all existing rows unchanged.
            let request = HabitCompletion.fetchRequest()
            request.predicate = NSPredicate(format: "habit == %@ AND date >= %@ AND date < %@",
                                            habit, firstDay as NSDate, today as NSDate)
            var existingDays = Set(try context.fetch(request).compactMap { row in
                row.date.map { calendar.startOfDay(for: $0) }
            })
            for (date, keys) in doneKeysByDay {
                let day = calendar.startOfDay(for: date)
                guard contains(day, from: firstDay, until: today), !existingDays.contains(day) else { continue }
                let done = links.filter { !ReminderLinkIdentity.storedKeys($0).isDisjoint(with: keys) }.count
                // Absence is ambiguous. Only import actual positive completion evidence.
                guard done > 0 else { continue }
                let row = HabitCompletion(context: context)
                row.id = UUID()
                row.habit = habit
                row.date = day
                row.source = historySource
                existingDays.insert(day)
                row.totalRequired = Int16(clamping: links.count)
                row.completedRequired = Int16(clamping: done)
                row.isComplete = done == links.count
            }
        }
        if context.hasChanges { try context.save() }
    }

    @MainActor
    private static func requiredLinks(for habit: Habit,
                                      in context: NSManagedObjectContext) throws -> [HabitReminderLink] {
        let request = HabitReminderLink.fetchRequest()
        request.predicate = NSPredicate(format: "habit == %@ AND isRequired == YES", habit)
        return try context.fetch(request)
    }

    @MainActor
    private static func completions(for habit: Habit, day: Date,
                                    in context: NSManagedObjectContext) throws -> [HabitCompletion] {
        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        let request = HabitCompletion.fetchRequest()
        request.predicate = NSPredicate(format: "habit == %@ AND date >= %@ AND date < %@",
                                        habit, day as NSDate, nextDay as NSDate)
        return try context.fetch(request)
    }

    // Date.>= / Date.<= can call an unavailable runtime symbol on iOS 27.2 beta.
    // Compare scalar timestamps for the half-open windows used by both sync paths.
    private static func contains(_ date: Date, from start: Date, until end: Date) -> Bool {
        let timestamp = date.timeIntervalSinceReferenceDate
        return timestamp >= start.timeIntervalSinceReferenceDate
            && timestamp < end.timeIntervalSinceReferenceDate
    }

    private static func requestRemindersAccessIfNeeded(store: EKEventStore) async -> Bool {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess, .authorized: return true
        case .notDetermined:
            do { return try await store.requestFullAccessToReminders() }
            catch { return false }
        default: return false
        }
    }
}
