import XCTest
import CoreData
import EventKit
@testable import habitSqaures

@MainActor
final class Habit_TrackerTests: XCTestCase {
    func testTitleEditPreservesComplexSchedule() {
        print("SCHEDULE complex: create fixtures")
        let store = EKEventStore()
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = EKCalendar(for: .reminder, eventStore: store)
        reminder.title = "Original"
        var due = DateComponents(year: 2026, month: 12, day: 20)
        due.calendar = Calendar(identifier: .gregorian)
        due.timeZone = TimeZone(secondsFromGMT: 3600)
        reminder.dueDateComponents = due
        let originalDueComponents = reminder.dueDateComponents
        reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .monthly, interval: 3,
            end: EKRecurrenceEnd(occurrenceCount: 8))]
        print("SCHEDULE: initialize form")
        let form = ReminderFormModel(reminder: reminder)
        print("SCHEDULE: form initialized")
        XCTAssertNil(form.selectedCalendarID, "An unsaved calendar has no persistent list identity")
        form.title = "Renamed"
        print("SCHEDULE: apply schedule")
        form.applySchedule(to: reminder)
        print("SCHEDULE: schedule applied")
        XCTAssertEqual(reminder.dueDateComponents, originalDueComponents)
        XCTAssertEqual(reminder.recurrenceRules?.first?.interval, 3)
        XCTAssertEqual(reminder.recurrenceRules?.first?.recurrenceEnd?.occurrenceCount, 8)
        print("SCHEDULE complex: assertions complete")
    }

    func testNonRepeatingReminderStaysNonRepeating() {
        print("SCHEDULE none: create fixtures")
        let store = EKEventStore()
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = EKCalendar(for: .reminder, eventStore: store)
        reminder.title = "One time"
        print("SCHEDULE: initialize form")
        let form = ReminderFormModel(reminder: reminder)
        print("SCHEDULE: form initialized")
        XCTAssertNil(form.selectedCalendarID, "An unsaved calendar has no persistent list identity")
        XCTAssertEqual(form.repeatConfiguration.kind, .none)
        form.title = "Renamed"
        print("SCHEDULE: apply schedule")
        form.applySchedule(to: reminder)
        print("SCHEDULE: schedule applied")
        XCTAssertTrue(reminder.recurrenceRules?.isEmpty ?? true)
        XCTAssertNil(reminder.dueDateComponents)
        print("SCHEDULE none: assertions complete")
    }

    func testPublishedWidgetCacheReplacesEqualCountMembership() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for id in ["old", "new"] {
            let payload = WidgetHabitTodayPayload(updatedAt: now, habitID: id, habitName: id,
                totalRequired: 1, completedRequired: 0, isComplete: false, days: [])
            WidgetSharedStore.publish(index: WidgetHabitsIndexPayload(updatedAt: now,
                habits: [WidgetHabitStub(id: id, name: id, colorHex: nil)]), today: [payload],
                snapshot: WidgetSnapshot(updatedAt: now, days: [], totalHabits: 1, completeHabits: 0), directory: directory)
        }
        XCTAssertNil(WidgetSharedStore.readToday(habitID: "old", directory: directory))
        XCTAssertEqual(WidgetSharedStore.readToday(habitID: "new", directory: directory)?.habitID, "new")
    }

    private let now = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 9, hour: 12))!

    private func context() -> NSManagedObjectContext {
        // Share the production model instance to avoid ambiguous generated-class lookup
        // when several fixture containers coexist with the running test host.
        let container = NSPersistentContainer(name: "HabitModel",
            managedObjectModel: PersistenceController.shared.container.managedObjectModel)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in precondition(error == nil) }
        return container.viewContext
    }

    private func habit(in context: NSManagedObjectContext, name: String = "Keep me") -> Habit {
        let habit = Habit(context: context)
        habit.id = UUID()
        habit.name = name
        habit.createdAt = now
        return habit
    }

    private func link(_ habit: Habit, key: String = "stamp:linked", required: Bool = true,
                      in context: NSManagedObjectContext) -> HabitReminderLink {
        let link = HabitReminderLink(context: context)
        link.id = UUID()
        link.habit = habit
        link.reminderIdentifier = key
        link.isRequired = required
        return link
    }

    private func row(_ habit: Habit, daysAgo: Int, source: String? = nil,
                     complete: Bool = true, in context: NSManagedObjectContext) -> HabitCompletion {
        let row = HabitCompletion(context: context)
        row.id = UUID()
        row.habit = habit
        row.date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)
        row.source = source
        row.isComplete = complete
        row.totalRequired = 3
        row.completedRequired = complete ? 3 : 1
        return row
    }

    private func reminder(completed: Bool = true, key: String = "linked") -> EKReminder {
        let reminder = EKReminder(eventStore: EKEventStore())
        reminder.title = "Read"
        reminder.url = URL(string: "habitsquares://reminder-link/\(key)")
        reminder.isCompleted = completed
        reminder.completionDate = completed ? now : nil
        return reminder
    }

    func testBackfillNeverRewritesExistingHistoryOrProvenance() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        let sources: [String?] = [nil, "manual", "seed", HabitCompletionEngine.liveSource, HabitCompletionEngine.historySource]
        let rows = sources.enumerated().map { row(habit, daysAgo: $0.offset + 1, source: $0.element,
                                                   complete: $0.offset % 2 == 0, in: context) }
        try context.save()
        let before = rows.map { ($0.objectID, $0.date, $0.source, $0.totalRequired, $0.completedRequired, $0.isComplete) }
        // Positive evidence that contradicts a stored partial day must not rewrite it either.
        let yesterday = Calendar.current.startOfDay(for: rows[1].date!)
        try HabitCompletionEngine.backfillHistory(in: context, doneKeysByDay: [yesterday: ["linked"]], now: now)
        for (row, old) in zip(rows, before) {
            XCTAssertEqual(row.objectID, old.0)
            XCTAssertEqual(row.date, old.1)
            XCTAssertEqual(row.source, old.2)
            XCTAssertEqual(row.totalRequired, old.3)
            XCTAssertEqual(row.completedRequired, old.4)
            XCTAssertEqual(row.isComplete, old.5)
        }
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), rows.count)
    }

    func testBackfillImportsPositiveEvidenceOnceAndSkipsTodayAndEmptyDays() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        let yesterday = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: -1, to: now)!)
        let emptyDay = Calendar.current.date(byAdding: .day, value: -1, to: yesterday)!
        let evidence: [Date: Set<String>] = [yesterday: ["linked"], emptyDay: [], now: ["linked"]]
        try HabitCompletionEngine.backfillHistory(in: context, doneKeysByDay: evidence, now: now)
        try HabitCompletionEngine.backfillHistory(in: context, doneKeysByDay: evidence, now: now)
        let rows = try context.fetch(HabitCompletion.fetchRequest())
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.date, yesterday)
        XCTAssertEqual(rows.first?.source, HabitCompletionEngine.historySource)
        XCTAssertEqual(rows.first?.completedRequired, 1)
        XCTAssertEqual(rows.first?.isComplete, true)
    }

    func testUnlinkingOrMissingRemindersCannotClearHistoryOrToday() throws {
        let context = context()
        let habit = habit(in: context)
        let link = link(habit, in: context)
        let past = row(habit, daysAgo: 1, source: HabitCompletionEngine.liveSource, in: context)
        let today = row(habit, daysAgo: 0, source: HabitCompletionEngine.liveSource, in: context)
        try context.save()
        try HabitCompletionEngine.updateToday(in: context, reminders: [], now: now)
        XCTAssertTrue(today.isComplete)
        context.delete(link)
        try context.save()
        try HabitCompletionEngine.backfillHistory(in: context, doneKeysByDay: [:], now: now)
        try HabitCompletionEngine.updateToday(in: context, reminders: [], now: now)
        XCTAssertTrue(past.isComplete)
        XCTAssertTrue(today.isComplete)
        XCTAssertEqual(today.totalRequired, 3)
    }

    func testLiveTodayCanCompleteAndUncompleteWithoutChangingYesterday() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        let past = row(habit, daysAgo: 1, in: context)
        let reminder = reminder()
        try HabitCompletionEngine.updateToday(in: context, reminders: [reminder], now: now)
        var today = try context.fetch(HabitCompletion.fetchRequest()).first { $0 !== past }
        XCTAssertEqual(today?.isComplete, true)
        XCTAssertEqual(today?.source, HabitCompletionEngine.liveSource)
        reminder.isCompleted = false
        reminder.completionDate = nil
        try HabitCompletionEngine.updateToday(in: context, reminders: [reminder], now: now)
        today = try context.fetch(HabitCompletion.fetchRequest()).first { $0 !== past }
        XCTAssertEqual(today?.isComplete, false)
        XCTAssertTrue(past.isComplete)
        XCTAssertEqual(past.totalRequired, 3)
    }

    func testLiveCompletionWindowIncludesMidnightAndExcludesAdjacentDays() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        let reminder = reminder()
        let start = Calendar.current.startOfDay(for: now)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start)!
        for (date, expected) in [(start.addingTimeInterval(-1), false), (start, true),
                                 (end.addingTimeInterval(-1), true), (end, false)] {
            reminder.completionDate = date
            try HabitCompletionEngine.updateToday(in: context, reminders: [reminder], now: now)
            let rows = try context.fetch(HabitCompletion.fetchRequest())
            XCTAssertEqual(rows.count, 1)
            XCTAssertEqual(rows.first?.isComplete, expected)
        }
    }

    func testAdvancedRecurringReminderCompletionReachesWidget() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        let completed = reminder()
        let pending = reminder(completed: false)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        let due = Calendar.current.dateComponents([.year, .month, .day], from: tomorrow)
        completed.dueDateComponents = due
        pending.dueDateComponents = due
        let fetched = ReminderService.mergeTodayReminders(incomplete: [pending], completed: [completed],
            day: now, includeCompletedRegardlessOfDueDate: true)
        XCTAssertEqual(fetched.count, 2)
        try HabitCompletionEngine.updateToday(in: context, reminders: fetched, now: now)
        // Publish a current-day completion so the widget writer includes the fixture.
        let completion = try XCTUnwrap(context.fetch(HabitCompletion.fetchRequest()).first)
        XCTAssertTrue(completion.isComplete)
        completion.date = Calendar.current.startOfDay(for: Date())
        try context.save()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        WidgetDataWriter.writeSnapshot(in: context, directory: directory)
        let payload = try XCTUnwrap(WidgetSharedStore.readToday(
            habitID: HabitID.stableString(for: habit.objectID), directory: directory))
        XCTAssertTrue(payload.isComplete)
        XCTAssertEqual(payload.days.last?.isComplete, true)
        XCTAssertEqual(payload.completedRequired, 1)
        XCTAssertEqual(ReminderService.mergeTodayReminders(incomplete: [], completed: [completed],
            day: now, includeCompletedRegardlessOfDueDate: false).count, 0)
    }

    func testLateIdentityAliasRestoresCompletionWithoutLosingOriginalLink() throws {
        let context = context()
        let habit = habit(in: context)
        let link = link(habit, key: "original-local-id", in: context)
        link.reminderKey = "original-local-id"
        link.ekReminderID = "original-local-id"
        let completed = reminder()
        try HabitCompletionEngine.updateToday(in: context, reminders: [completed], now: now)
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), 0)
        // Represents an external ID learned from an exact lookup of the original ID.
        ReminderLinkIdentity.remember(["original-local-id", "linked"], on: link)
        XCTAssertEqual(ReminderLinkIdentity.storedKeys(link), ["original-local-id", "linked"])
        try HabitCompletionEngine.updateToday(in: context, reminders: [completed], now: now)
        XCTAssertTrue(try XCTUnwrap(context.fetch(HabitCompletion.fetchRequest()).first).isComplete)
        XCTAssertEqual(link.reminderIdentifier, "original-local-id")
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        try HabitCompletionEngine.backfillHistory(in: context, doneKeysByDay: [yesterday: ["linked"]], now: now)
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), 2)
        XCTAssertFalse(ReminderLinkIdentity.matches(reminder(key: "unrelated"), link: link))
    }

    func testLearningAliasesNeverDropsDistinctKnownIdentities() throws {
        let context = context()
        let habit = habit(in: context)
        let link = link(habit, key: "one", in: context)
        link.reminderKey = "two"
        link.ekReminderID = "three"
        ReminderLinkIdentity.remember(["four"], on: link)
        XCTAssertEqual(ReminderLinkIdentity.storedKeys(link), ["one", "two", "three"])
    }

    func testRecurringSplitIDsCreditScheduledDaysIncludingEarlyCompletion() throws {
        let context = context()
        let habit = habit(in: context, name: "Morning Workout")
        _ = link(habit, key: "next-occurrence", in: context)
        try context.save()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let family = HabitCompletionEngine.ReminderFamily(created: now, calendarID: "same-calendar",
            title: "Morning workout", notes: "Created by HabitSquares for habit: Morning Workout")
        func occurrence(_ offset: Int, key: String, completed: Bool) -> HabitCompletionEngine.ReminderOccurrence {
            .init(keys: [key], family: family, recurring: !completed, completed: completed,
                  scheduledDate: calendar.date(byAdding: .day, value: offset, to: today),
                  completionDate: completed ? calendar.date(byAdding: .day, value: min(offset, 0), to: today) : nil)
        }
        let occurrences = [occurrence(-1, key: "completed-9", completed: true),
                           occurrence(0, key: "completed-10", completed: true),
                           occurrence(1, key: "completed-11", completed: true),
                           occurrence(2, key: "next-occurrence", completed: false)]
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: occurrences, now: today)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: occurrences, now: today)
        let rows = try context.fetch(HabitCompletion.fetchRequest())
        XCTAssertEqual(rows.count, 3)
        XCTAssertTrue(rows.allSatisfy(\.isComplete))
        XCTAssertEqual(Set(rows.compactMap(\.date)), Set([-1, 0, 1].compactMap { calendar.date(byAdding: .day, value: $0, to: today) }))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        WidgetDataWriter.writeSnapshot(in: context, directory: directory)
        let payload = try XCTUnwrap(WidgetSharedStore.readToday(habitID: HabitID.stableString(for: habit.objectID), directory: directory))
        XCTAssertEqual(payload.days.filter(\.isComplete).count, 3)
        XCTAssertTrue(payload.isComplete)
    }

    func testRecurringRecoveryRejectsDifferentMetadataAndAmbiguousAnchors() throws {
        let context = context()
        let habit = habit(in: context)
        let link = link(habit, key: "anchor", in: context)
        let family = HabitCompletionEngine.ReminderFamily(created: now, calendarID: "calendar",
            title: "Read", notes: "Created by HabitSquares for habit: Keep me")
        let other = HabitCompletionEngine.ReminderFamily(created: now.addingTimeInterval(1), calendarID: "calendar",
            title: "Read", notes: family.notes)
        let anchor = HabitCompletionEngine.ReminderOccurrence(keys: ["anchor"], family: family,
            recurring: true, completed: false, scheduledDate: now, completionDate: nil)
        let wrong = HabitCompletionEngine.ReminderOccurrence(keys: ["wrong"], family: other,
            recurring: false, completed: true, scheduledDate: now, completionDate: now)
        XCTAssertEqual(HabitCompletionEngine.matchedOccurrences(for: link, allLinks: [link], occurrences: [anchor, wrong]).count, 1)
        let duplicate = HabitCompletionEngine.ReminderOccurrence(keys: ["duplicate"], family: family,
            recurring: true, completed: false, scheduledDate: now, completionDate: nil)
        let completed = HabitCompletionEngine.ReminderOccurrence(keys: ["done"], family: family,
            recurring: false, completed: true, scheduledDate: now, completionDate: now)
        XCTAssertEqual(HabitCompletionEngine.matchedOccurrences(for: link, allLinks: [link], occurrences: [anchor, duplicate, completed]).count, 1)
        let secondLink = self.link(habit, key: "done", in: context)
        XCTAssertEqual(HabitCompletionEngine.matchedOccurrences(for: link, allLinks: [link, secondLink], occurrences: [anchor, completed]).count, 1)
    }

    func testScheduledSyncPreservesManualAndPastRowsAndMissingEvidence() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, key: "exact", in: context)
        let past = row(habit, daysAgo: 1, source: "seed", complete: false, in: context)
        let manual = row(habit, daysAgo: 0, source: "manual", complete: false, in: context)
        try context.save()
        let records = [past, manual].map { item in
            HabitCompletionEngine.ReminderOccurrence(keys: ["exact"], family: nil, recurring: false,
                completed: true, scheduledDate: item.date, completionDate: now)
        }
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: records, now: now)
        XCTAssertFalse(past.isComplete)
        XCTAssertFalse(manual.isComplete)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [], now: now)
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), 2)
    }

    func testDelayedImportPromotesYesterdayManagedRowWithoutReplacingItsID() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, key: "exact", in: context)
        let yesterday = row(habit, daysAgo: 1, source: HabitCompletionEngine.liveSource,
                            complete: false, in: context)
        yesterday.totalRequired = 1
        yesterday.completedRequired = 0
        try context.save()
        let originalID = yesterday.id
        let completed = HabitCompletionEngine.ReminderOccurrence(keys: ["exact"], family: nil,
            recurring: false, completed: true, scheduledDate: yesterday.date, completionDate: yesterday.date)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [completed], now: now)
        XCTAssertTrue(yesterday.isComplete)
        XCTAssertEqual(yesterday.completedRequired, 1)
        XCTAssertEqual(yesterday.id, originalID)
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), 1)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [], now: now)
        XCTAssertTrue(yesterday.isComplete)
    }

    func testOverdueWorkoutCreditsActualDayAndRemovesOnlyItsManagedDueDayCredit() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, key: "exact", in: context)
        let yesterday = row(habit, daysAgo: 1, source: HabitCompletionEngine.liveSource, in: context)
        yesterday.totalRequired = 1
        yesterday.completedRequired = 1
        try context.save()
        let originalID = yesterday.id
        let completed = HabitCompletionEngine.ReminderOccurrence(keys: ["exact"], family: nil,
            recurring: false, completed: true, scheduledDate: yesterday.date, completionDate: now)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [completed], now: now)
        XCTAssertFalse(yesterday.isComplete)
        XCTAssertEqual(yesterday.completedRequired, 0)
        XCTAssertEqual(yesterday.id, originalID)
        let today = try XCTUnwrap(context.fetch(HabitCompletion.fetchRequest()).first { $0 !== yesterday })
        XCTAssertEqual(today.date, Calendar.current.startOfDay(for: now))
        XCTAssertTrue(today.isComplete)
        try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [completed], now: now)
        XCTAssertEqual(try context.count(for: HabitCompletion.fetchRequest()), 2)
        XCTAssertTrue(today.isComplete)
    }

    func testMovingLateCreditNeverClearsManualOrUnexplainedHistory() throws {
        for source in [nil, "manual", "seed"] as [String?] {
            let context = context()
            let habit = habit(in: context)
            _ = link(habit, key: "exact", in: context)
            let past = row(habit, daysAgo: 1, source: source, in: context)
            past.totalRequired = 1
            past.completedRequired = 1
            try context.save()
            let completed = HabitCompletionEngine.ReminderOccurrence(keys: ["exact"], family: nil,
                recurring: false, completed: true, scheduledDate: past.date, completionDate: now)
            try HabitCompletionEngine.syncScheduledRecords(in: context, occurrences: [completed], now: now)
            XCTAssertTrue(past.isComplete)
            XCTAssertEqual(past.source, source)
        }
    }

    func testNewListRejectsBlankNameBeforeWritingToReminders() throws {
        let store = EKEventStore()
        XCTAssertThrowsError(try ReminderListStore.create(title: " \n  ", sourceID: nil, in: store)) { error in
            guard case ReminderListStore.CreationError.emptyName = error else {
                return XCTFail("Expected a blank-list-name error")
            }
        }
    }

    func testNewReminderListPersistsAndAcceptsAReminder() async throws {
#if targetEnvironment(simulator)
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            throw XCTSkip("Simulator needs full Reminders access for the EventKit integration check")
        }
        let store = EKEventStore()
        let source = try XCTUnwrap(ReminderListStore.accounts(in: store).first)
        let name = "HabitSquares list test \(UUID().uuidString)"
        let list = try ReminderListStore.create(title: "  \(name)  ", sourceID: source.sourceIdentifier, in: store)
        defer { try? store.removeCalendar(list, commit: true) }
        XCTAssertEqual(list.title, name)
        XCTAssertEqual(list.source.sourceIdentifier, source.sourceIdentifier)
        XCTAssertTrue(ReminderListStore.editableLists(in: store).contains { $0.calendarIdentifier == list.calendarIdentifier })
        let empty: [EKReminder]? = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: store.predicateForReminders(in: [list])) { continuation.resume(returning: $0) }
        }
        XCTAssertEqual(try XCTUnwrap(empty).count, 0)
        let reminder = EKReminder(eventStore: store)
        reminder.title = "Test reminder in new list"
        reminder.calendar = list
        try store.save(reminder, commit: true)
        let fetched = try XCTUnwrap(store.calendarItem(withIdentifier: reminder.calendarItemIdentifier) as? EKReminder)
        XCTAssertEqual(fetched.calendar.calendarIdentifier, list.calendarIdentifier)
#else
        throw XCTSkip("Disposable list creation is tested on the simulator only")
#endif
    }

    func testLegacyAndManualTodayRowsArePreserved() throws {
        for source in [nil, "manual", "seed"] as [String?] {
            let context = context()
            let habit = habit(in: context)
            _ = link(habit, in: context)
            let today = row(habit, daysAgo: 0, source: source, in: context)
            try context.save()
            try HabitCompletionEngine.updateToday(in: context, reminders: [reminder(completed: false)], now: now)
            XCTAssertTrue(today.isComplete)
            XCTAssertEqual(today.source, source)
            XCTAssertEqual(today.totalRequired, 3)
        }
    }

    func testUnresolvedRequiredLinkPreventsPartialFetchFromClearingToday() throws {
        let context = context()
        let habit = habit(in: context)
        _ = link(habit, in: context)
        _ = link(habit, key: "missing", in: context)
        let today = row(habit, daysAgo: 0, source: HabitCompletionEngine.liveSource, in: context)
        try context.save()
        try HabitCompletionEngine.updateToday(in: context, reminders: [reminder(completed: false)], now: now)
        XCTAssertTrue(today.isComplete)
        XCTAssertEqual(today.completedRequired, 3)
    }

    func testLinkPopulationPreservesReminderURLNotesRecurrenceAndSchedule() throws {
        let context = context()
        let habit = habit(in: context)
        let reminder = EKReminder(eventStore: EKEventStore())
        reminder.title = "Original title"
        reminder.notes = "Original notes including a link https://example.com"
        reminder.url = URL(string: "https://example.com/original?keep=1")
        reminder.dueDateComponents = DateComponents(year: 2026, month: 11, day: 10, hour: 9)
        reminder.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 2, end: nil)]
        reminder.priority = 5
        let originalURL = reminder.url
        let originalDue = reminder.dueDateComponents
        let linked = HabitReminderLink(context: context)
        linked.habit = habit
        ReminderLinkIdentity.populate(linked, from: reminder, required: true)
        try context.save()
        XCTAssertEqual(reminder.url, originalURL)
        XCTAssertEqual(reminder.notes, "Original notes including a link https://example.com")
        XCTAssertEqual(reminder.title, "Original title")
        XCTAssertEqual(reminder.dueDateComponents, originalDue)
        XCTAssertEqual(reminder.recurrenceRules?.first?.frequency, .weekly)
        XCTAssertEqual(reminder.recurrenceRules?.first?.interval, 2)
        XCTAssertEqual(reminder.priority, 5)
        XCTAssertEqual(linked.title, "Original title")
        XCTAssertTrue(linked.isRequired)
        XCTAssertNotNil(linked.id)
    }

    func testLinkIdentityDoesNotStampAnEmptyURLAndKeepsExistingStamp() throws {
        let reminder = EKReminder(eventStore: EKEventStore())
        _ = ReminderLinkIdentity.identifier(for: reminder)
        XCTAssertNil(reminder.url)
        reminder.url = URL(string: "habitsquares://reminder-link/old-stamp")
        XCTAssertEqual(ReminderLinkIdentity.identifier(for: reminder), "old-stamp")
        XCTAssertEqual(reminder.url?.absoluteString, "habitsquares://reminder-link/old-stamp")
    }

    func testLegacyLinkAliasesAndMissingKeysAreSafe() throws {
        let context = context()
        let habit = habit(in: context)
        let link = HabitReminderLink(context: context)
        link.habit = habit
        XCTAssertTrue(ReminderLinkIdentity.storedKeys(link).isEmpty) // Previously undefined-key crash.
        link.ekReminderID = "id:legacy-item"
        link.reminderKey = "ext:legacy-external"
        XCTAssertEqual(ReminderLinkIdentity.storedKeys(link), ["legacy-item", "legacy-external"])
        link.reminderIdentifier = "stamp:linked"
        XCTAssertTrue(ReminderLinkIdentity.matches(reminder(), link: link))
        XCTAssertTrue(ReminderLinkIdentity.storedKeys(link).contains("legacy-item"))
    }

    func testSQLiteReopenPreservesHabitIDsHistoryAndLegacyLinks() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Disposable fixture only; no production store is opened or migrated.
        let url = directory.appendingPathComponent("HabitModel.sqlite")
        let model = PersistenceController.shared.container.managedObjectModel
        func open() throws -> NSPersistentContainer {
            let container = NSPersistentContainer(name: "HabitModel", managedObjectModel: model)
            container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
            var failure: Error?
            container.loadPersistentStores { _, error in failure = error }
            if let failure { throw failure }
            return container
        }
        let first = try open()
        let habit = habit(in: first.viewContext)
        let id = habit.id
        let link = link(habit, in: first.viewContext)
        link.ekReminderID = "legacy-item"
        let completion = row(habit, daysAgo: 5, source: "manual", in: first.viewContext)
        try first.viewContext.save()
        let objectURI = habit.objectID.uriRepresentation()
        let completionID = completion.id
        for store in first.persistentStoreCoordinator.persistentStores {
            try first.persistentStoreCoordinator.remove(store)
        }
        let reopened = try open()
        let loaded = try XCTUnwrap(reopened.viewContext.fetch(Habit.fetchRequest()).first)
        XCTAssertEqual(loaded.id, id)
        XCTAssertEqual(loaded.objectID.uriRepresentation(), objectURI)
        let savedRow = try XCTUnwrap(reopened.viewContext.fetch(HabitCompletion.fetchRequest()).first)
        XCTAssertEqual(savedRow.id, completionID)
        XCTAssertTrue(savedRow.isComplete)
        XCTAssertEqual(savedRow.source, "manual")
        XCTAssertEqual(savedRow.totalRequired, 3)
        XCTAssertEqual(try reopened.viewContext.fetch(HabitReminderLink.fetchRequest()).first?.ekReminderID, "legacy-item")
        XCTAssertEqual(reopened.persistentStoreDescriptions.first?.url, url)
    }

    func testWidgetRejectsDeletedHabitWithoutDeletingCacheFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = WidgetHabitTodayPayload(updatedAt: now, habitID: "old", habitName: "Keep history",
            totalRequired: 2, completedRequired: 2, isComplete: true, days: [])
        WidgetSharedStore.writeToday(payload, directory: directory)
        WidgetSharedStore.writeHabitsIndex(WidgetHabitsIndexPayload(updatedAt: now,
            habits: [WidgetHabitStub(id: "old", name: "Keep history")]), directory: directory)
        XCTAssertNotNil(WidgetSharedStore.readToday(habitID: "old", directory: directory))
        WidgetSharedStore.writeHabitsIndex(WidgetHabitsIndexPayload(updatedAt: now, habits: []), directory: directory)
        XCTAssertNil(WidgetSharedStore.readToday(habitID: "old", directory: directory))
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.appendingPathComponent(
            WidgetSharedStore.todayFileName(for: "old")).path))
        XCTAssertNil(WidgetSharedStore.readToday(habitID: "other", directory: directory))
    }

    func testWidgetWriterPublishesCorrectCountsAndEmptyIndexAfterDeletion() throws {
        let context = context()
        let habit = habit(in: context)
        let completion = row(habit, daysAgo: 0, in: context)
        completion.date = Calendar.current.startOfDay(for: Date())
        try context.save()
        let hid = HabitID.stableString(for: habit.objectID)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        WidgetDataWriter.writeSnapshot(in: context, directory: directory)
        let payload = try XCTUnwrap(WidgetSharedStore.readToday(habitID: hid, directory: directory))
        XCTAssertEqual(payload.totalRequired, 3)
        XCTAssertEqual(payload.completedRequired, 3)
        XCTAssertTrue(payload.isComplete)
        context.delete(habit)
        try context.save()
        WidgetDataWriter.writeSnapshot(in: context, directory: directory)
        XCTAssertEqual(WidgetSharedStore.readHabitsIndex(directory: directory)?.habits.count, 0)
        XCTAssertEqual(WidgetSharedStore.readSnapshot(directory: directory)?.totalHabits, 0)
        XCTAssertNil(WidgetSharedStore.readToday(habitID: hid, directory: directory))
    }
    func testMidnightHidesStaleTodaySummaryButRetainsHistoricalPayload() throws {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        let payload = WidgetHabitTodayPayload(updatedAt: yesterday, habitID: "habit", habitName: "History",
            totalRequired: 1, completedRequired: 1, isComplete: true,
            days: [WidgetDay(dateKey: "2026-11-08", isComplete: true)])
        XCTAssertNil(WidgetSharedStore.currentSummary(payload, now: now))
        XCTAssertNotNil(WidgetSharedStore.currentSummary(payload, now: yesterday))
        XCTAssertEqual(payload.days.first?.isComplete, true)
    }

    func testOptionalLinksDoNotBlockTodayAndHabitsDoNotShareCompletions() throws {
        let context = context()
        let first = habit(in: context, name: "First")
        _ = link(first, in: context)
        _ = link(first, key: "optional", required: false, in: context)
        let second = habit(in: context, name: "Second")
        _ = link(second, key: "other", in: context)
        try HabitCompletionEngine.updateToday(in: context, reminders: [reminder()], now: now)
        let rows = try context.fetch(HabitCompletion.fetchRequest())
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.habit, first)
        XCTAssertEqual(rows.first?.totalRequired, 1)
        XCTAssertEqual(rows.first?.isComplete, true)
    }

    func testLinkSaveIsIdempotentAndPreservesExistingLinksAndReminderMetadata() throws {
        let context = context()
        let first = habit(in: context, name: "First")
        let second = habit(in: context, name: "Second")
        let reminder = reminder()
        reminder.notes = "Do not replace"
        let originalURL = reminder.url
        try ReminderLinker.save([reminder], requiredKeys: ["linked"], habit: first, in: context)
        try ReminderLinker.save([reminder], requiredKeys: [], habit: first, in: context)
        try ReminderLinker.save([reminder], requiredKeys: ["linked"], habit: second, in: context)
        let links = try context.fetch(HabitReminderLink.fetchRequest())
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(links.first?.habit, first)
        XCTAssertEqual(links.first?.isRequired, true)
        XCTAssertEqual(links.first?.reminderIdentifier, "linked")
        XCTAssertEqual(reminder.url, originalURL)
        XCTAssertEqual(reminder.notes, "Do not replace")
    }

    func testFailedLinkSaveDoesNotRollBackUnrelatedPendingEdits() throws {
        let context = context()
        let habit = habit(in: context)
        try context.save()
        habit.name = "Unsaved user edit"
        let invalidExistingLink = HabitReminderLink(context: context) // Required habit is absent.
        XCTAssertThrowsError(try ReminderLinker.save([reminder()], requiredKeys: ["linked"],
                                                   habit: habit, in: context))
        XCTAssertEqual(habit.name, "Unsaved user edit")
        XCTAssertTrue(context.insertedObjects.contains(invalidExistingLink))
        let links = try context.fetch(HabitReminderLink.fetchRequest())
        XCTAssertFalse(links.contains { $0.habit == habit })
    }

    func testInterruptedWidgetPublicationCannotDisplayRemovedHabitAggregate() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        WidgetSharedStore.writeHabitsIndex(WidgetHabitsIndexPayload(updatedAt: now, habits: []), directory: directory)
        WidgetSharedStore.writeSnapshot(WidgetSnapshot(updatedAt: now,
            days: [WidgetDay(dateKey: "2026-11-09", isComplete: true)], totalHabits: 1, completeHabits: 1),
            directory: directory)
        XCTAssertNil(WidgetSharedStore.readSnapshot(directory: directory))
    }

}
