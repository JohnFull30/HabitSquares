import SwiftUI
import EventKit
import CoreData

struct AddRemindersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject private var eventKitSyncCoordinator: EventKitSyncCoordinator

    let habit: NSManagedObject

    @State private var store = EKEventStore()
    @StateObject private var accessCoordinator = ReminderAccessCoordinator()

    @State private var showNewReminderSheet = false
    @State private var showNewListSheet = false
    @State private var reminderCalendars: [EKCalendar] = []
    @State private var isSavingLinks = false
    @State private var linkSaveError: String?
    @State private var isReloadingFromCoordinator = false
    @State private var hasAttemptedAccessRequest = false

    private var habitName: String {
        (habit.value(forKey: "name") as? String) ?? "Habit"
    }

    @State private var allReminders: [EKReminder] = []
    @State private var query: String = ""

    @State private var selectedKeys: Set<String> = []
    @State private var linkedToThisHabitKeys: Set<String> = []
    @State private var linkedAnywhereKeys: Set<String> = []
    @State private var requiredKeys: Set<String> = []

    private enum FilterMode: String, CaseIterable {
        case suggested = "Suggested"
        case all = "All"
    }

    private enum ReminderLinkPolicy {
        case oneHabitOnly
        case allowMultipleHabits
    }

    private enum ReminderRowState {
        case linkedToThisHabit
        case linkedToAnotherHabit
        case available
    }

    @State private var filterMode: FilterMode = .suggested
    @State private var selectedCalendarID: String? = nil

    private let reminderLinkPolicy: ReminderLinkPolicy = .oneHabitOnly

    private func handleCreatedReminder(_ r: EKReminder, isRequired: Bool) {
        if !allReminders.contains(where: { $0.calendarItemIdentifier == r.calendarItemIdentifier }) {
            allReminders.append(r)
        }

        selectedCalendarID = r.calendar.calendarIdentifier

        let key = stableIdentifierToStore(for: r)
        selectedKeys.insert(key)

        if isRequired {
            requiredKeys.insert(key)
        } else {
            requiredKeys.remove(key)
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Add Reminders")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }

                    if accessCoordinator.accessState == .authorized {
                        ToolbarItem(placement: .topBarTrailing) {
                            Menu {
                                Picker("Filter", selection: $filterMode) {
                                    ForEach(FilterMode.allCases, id: \.self) { mode in
                                        Text(mode.rawValue).tag(mode)
                                    }
                                }
                            } label: {
                                Image(systemName: "line.3.horizontal.decrease.circle")
                                    .symbolRenderingMode(.hierarchical)
                            }
                            .accessibilityLabel("Filter")
                        }

                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                Task {
                                    guard !isSavingLinks else { return }
                                    isSavingLinks = true
                                    defer { isSavingLinks = false }
                                    if await saveLinksAsync() { dismiss() }
                                }
                            }
                            .disabled(selectedKeys.isEmpty || isSavingLinks)
                        }
                    }
                }
                .alert("Couldn’t link reminders", isPresented: Binding(
                    get: { linkSaveError != nil }, set: { if !$0 { linkSaveError = nil } }
                )) {
                    Button("OK") { linkSaveError = nil }
                } message: {
                    Text(linkSaveError ?? "Please try again.")
                }
                .task {
                    await prepareReminderAccessAndData()
                }
                .onReceive(eventKitSyncCoordinator.$refreshTick) { _ in
                    guard accessCoordinator.accessState == .authorized else { return }
                    reloadFromCoordinator()
                }
                .sheet(isPresented: $showNewListSheet) {
                    NewReminderListSheet(eventStore: store, preferredCalendarID: selectedCalendarID) { list in
                        reminderCalendars = ReminderListStore.editableLists(in: store)
                        selectedCalendarID = list.calendarIdentifier
                        filterMode = .all
                        query = ""
                    }
                }
                .sheet(isPresented: $showNewReminderSheet) {
                    NewReminderSheet(
                        eventStore: store,
                        habitName: habitName,
                        initialCalendarID: selectedCalendarID
                    ) { newReminder, isRequired in
                        handleCreatedReminder(newReminder, isRequired: isRequired)
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch accessCoordinator.accessState {
        case .authorized:
            VStack(spacing: 12) {
                glassHeader

                List {
                    if filteredReminders.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "repeat")
                                .font(.title2)
                                .foregroundStyle(.secondary)

                            Text("No Eligible Reminders")
                                .font(.headline)

                            Text(emptyStateMessage)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .listRowBackground(Color.clear)
                    } else {
                        if !linkedFilteredReminders.isEmpty {
                            Section("Already Linked") {
                                ForEach(linkedFilteredReminders, id: \.calendarItemIdentifier) { r in
                                    reminderRow(r)
                                }
                            }
                        }

                        if !blockedFilteredReminders.isEmpty {
                            Section("Linked to Another Habit") {
                                ForEach(blockedFilteredReminders, id: \.calendarItemIdentifier) { r in
                                    reminderRow(r)
                                }
                            }
                        }

                        if !availableFilteredReminders.isEmpty {
                            Section("Available to Link") {
                                ForEach(availableFilteredReminders, id: \.calendarItemIdentifier) { r in
                                    reminderRow(r)
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }

        case .denied:
            ReminderPermissionDeniedView()

        case .unknown:
            VStack(spacing: 16) {
                ProgressView()
                Text("Checking Reminders access…")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        }
    }

    private func prepareReminderAccessAndData() async {
        accessCoordinator.refreshStatus()

        if accessCoordinator.accessState == .unknown && !hasAttemptedAccessRequest {
            hasAttemptedAccessRequest = true
            await accessCoordinator.requestAccess()
        }

        guard accessCoordinator.accessState == .authorized else {
            await MainActor.run {
                allReminders = []
                selectedKeys = []
                requiredKeys = []
                selectedCalendarID = nil
            }
            return
        }

        await loadAuthorizedData()
    }

    private func reloadFromCoordinator() {
        guard !isReloadingFromCoordinator else { return }

        isReloadingFromCoordinator = true

        Task {
            await loadAuthorizedData()

            await MainActor.run {
                isReloadingFromCoordinator = false
            }
        }
    }

    private var glassHeader: some View {
        VStack(spacing: 10) {
            HStack {
                Text("List")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Spacer()

                Menu {
                    Button { showNewListSheet = true } label: {
                        Label("New List…", systemImage: "plus")
                    }
                    Divider()

                    Button("All Lists") {
                        selectedCalendarID = nil
                    }

                    Divider()

                    ForEach(orderedCalendars, id: \.calendarIdentifier) { cal in
                        Button {
                            selectedCalendarID = cal.calendarIdentifier
                        } label: {
                            if selectedCalendarID == cal.calendarIdentifier {
                                Label(cal.title, systemImage: "checkmark")
                            } else {
                                Text(cal.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(selectedCalendarTitle)
                            .foregroundStyle(.primary)

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                }
                .menuOrder(.fixed)
                .accessibilityIdentifier("reminderListMenu")
            }

            TextField("Search reminders", text: $query)
                .textFieldStyle(.roundedBorder)

            Button {
                showNewReminderSheet = true
            } label: {
                Label("New Reminder", systemImage: "plus.circle")
                    .font(.subheadline)
            }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.separator.opacity(0.35))
        )
        .padding(.horizontal)
        .padding(.top, 4)
    }

    private var eligibleReminders: [EKReminder] {
        allReminders.filter(isEligibleReminderForHabitBrowser)
    }

    private var availableCalendars: [EKCalendar] {
        reminderCalendars
    }

    private var orderedCalendars: [EKCalendar] {
        let selectedID = selectedCalendarID

        return availableCalendars.sorted { lhs, rhs in
            let lhsIsSelected = lhs.calendarIdentifier == selectedID
            let rhsIsSelected = rhs.calendarIdentifier == selectedID

            if lhsIsSelected != rhsIsSelected {
                return lhsIsSelected
            }

            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    private var selectedCalendarTitle: String {
        guard let selectedCalendarID else { return "All Lists" }

        return availableCalendars.first(where: { $0.calendarIdentifier == selectedCalendarID })?.title
            ?? "All Lists"
    }

    private var emptyStateMessage: String {
        switch filterMode {
        case .suggested:
            return "Only recurring reminders from editable lists are eligible. Try switching to All or choosing another list."
        case .all:
            return "No recurring reminders were found in the current list selection."
        }
    }

    private var filteredReminders: [EKReminder] {
        let base: [EKReminder] = {
            switch filterMode {
            case .suggested:
                let now = Date()
                let start = Calendar.current.startOfDay(for: now)
                let end = Calendar.current.date(byAdding: .day, value: 7, to: start)!

                return eligibleReminders.filter { r in
                    if let due = r.dueDateComponents?.date, due.compare(start) != .orderedAscending && due.compare(end) == .orderedAscending { return true }
                    if r.isCompleted, let cd = r.completionDate, cd.compare(start) != .orderedAscending && cd.compare(end) == .orderedAscending { return true }
                    return false
                }

            case .all:
                return eligibleReminders
            }
        }()

        let calendarFiltered: [EKReminder] = {
            guard let id = selectedCalendarID else { return base }
            return base.filter { $0.calendar.calendarIdentifier == id }
        }()

        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched: [EKReminder] = {
            guard !trimmed.isEmpty else { return calendarFiltered }
            let q = trimmed.lowercased()

            return calendarFiltered.filter {
                $0.title.lowercased().contains(q) ||
                $0.calendar.title.lowercased().contains(q)
            }
        }()

        return dedupeForPickerUI(searched)
    }

    private var linkedFilteredReminders: [EKReminder] {
        filteredReminders.filter { rowState(for: $0) == .linkedToThisHabit }
    }

    private var blockedFilteredReminders: [EKReminder] {
        filteredReminders.filter { rowState(for: $0) == .linkedToAnotherHabit }
    }

    private var availableFilteredReminders: [EKReminder] {
        filteredReminders.filter { rowState(for: $0) == .available }
    }

    private func isEligibleReminderForHabitBrowser(_ reminder: EKReminder) -> Bool {
        let trimmedTitle = reminder.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return false }
        guard reminder.calendar.allowsContentModifications else { return false }
        guard isRecurring(reminder) else { return false }
        return true
    }

    private func isRecurring(_ reminder: EKReminder) -> Bool {
        !(reminder.recurrenceRules?.isEmpty ?? true)
    }

    private func rowState(for reminder: EKReminder) -> ReminderRowState {
        let keys = ReminderLinkIdentity.keys(for: reminder)
        if !linkedToThisHabitKeys.isDisjoint(with: keys) { return .linkedToThisHabit }
        if reminderLinkPolicy == .oneHabitOnly && !linkedAnywhereKeys.isDisjoint(with: keys) {
            return .linkedToAnotherHabit
        }
        return .available
    }

    private func dedupeForPickerUI(_ reminders: [EKReminder]) -> [EKReminder] {
        let groups = Dictionary(grouping: reminders, by: { pickerIdentity(for: $0) })

        func score(_ r: EKReminder) -> Double {
            let now = Date().timeIntervalSince1970
            let due = r.dueDateComponents?.date?.timeIntervalSince1970 ?? -9e15
            let comp = r.completionDate?.timeIntervalSince1970 ?? -9e15

            let dueScore = (due > 0) ? -abs(due - now) : -9e15
            let compScore = (comp > 0) ? -abs(comp - now) : -9e15
            let completedBump = r.isCompleted ? 1_000_000 : 0

            return max(dueScore, compScore) + Double(completedBump)
        }

        let chosen = groups.values.compactMap { bucket -> EKReminder? in
            bucket.max(by: { score($0) < score($1) })
        }

        return chosen.sorted {
            if $0.calendar.title != $1.calendar.title {
                return $0.calendar.title.localizedCaseInsensitiveCompare($1.calendar.title) == .orderedAscending
            }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
    }

    private func pickerIdentity(for r: EKReminder) -> String {
        if let stamped = stampedUUID(from: r) { return "stamp:\(stamped)" }
        if let ext = r.calendarItemExternalIdentifier, !ext.isEmpty { return "ext:\(ext)" }
        return "id:\(r.calendarItemIdentifier)"
    }

    private func reminderRow(_ r: EKReminder) -> some View {
        let selectionKey = stableIdentifierToStore(for: r)
        let state = rowState(for: r)
        let isSelected = selectedKeys.contains(selectionKey)

        let isLinkedToThisHabit = state == .linkedToThisHabit
        let isLinkedToAnotherHabit = state == .linkedToAnotherHabit
        let isDisabled = isLinkedToThisHabit || isLinkedToAnotherHabit

        return Button {
            guard !isDisabled else { return }
            toggleSelected(key: selectionKey)
        } label: {
            HStack(spacing: 12) {
                Image(systemName:
                    isLinkedToThisHabit ? "link" :
                    isLinkedToAnotherHabit ? "lock" :
                    (isSelected ? "checkmark.circle.fill" : "circle")
                )
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(
                    isDisabled ? .secondary : (isSelected ? .primary : .secondary)
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(r.title)
                        .foregroundStyle(isDisabled ? .secondary : .primary)

                    HStack(spacing: 6) {
                        Text(r.calendar.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("•")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("Repeats")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if isLinkedToAnotherHabit {
                            Text("•")
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Text("Used by another habit")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                if isSelected && !isDisabled {
                    Toggle("Required", isOn: Binding(
                        get: { requiredKeys.contains(selectionKey) },
                        set: { newValue in
                            if newValue {
                                requiredKeys.insert(selectionKey)
                            } else {
                                requiredKeys.remove(selectionKey)
                            }
                        }
                    ))
                    .labelsHidden()
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    private func toggleSelected(key: String) {
        if selectedKeys.contains(key) {
            selectedKeys.remove(key)
            requiredKeys.remove(key)
        } else {
            selectedKeys.insert(key)
            requiredKeys.insert(key)
        }
    }

    private func loadAuthorizedData() async {
        let reminders = await fetchAllReminders()

        await MainActor.run {
            allReminders = reminders
            reminderCalendars = ReminderListStore.editableLists(in: store)
            hydrateAlreadyLinked()

            if selectedCalendarID == nil {
                let systemDefaultID = store.defaultCalendarForNewReminders()?.calendarIdentifier

                selectedCalendarID =
                    availableCalendars.first(where: { $0.calendarIdentifier == systemDefaultID })?.calendarIdentifier
                    ?? availableCalendars.first?.calendarIdentifier
            } else if availableCalendars.contains(where: { $0.calendarIdentifier == selectedCalendarID }) == false {
                selectedCalendarID = availableCalendars.first?.calendarIdentifier
            }
        }
    }

    private func fetchAllReminders() async -> [EKReminder] {
        let calendars = store.calendars(for: .reminder)
        let predicate = store.predicateForReminders(in: calendars)

        return await withCheckedContinuation { cont in
            store.fetchReminders(matching: predicate) { reminders in
                cont.resume(returning: reminders ?? [])
            }
        }
    }

    private func hydrateAlreadyLinked() {
        guard let linkEntityName = guessLinkEntityName(in: viewContext),
              let linkToHabitKey = findRelationshipKey(
                entityName: linkEntityName,
                destinationEntityName: "Habit",
                in: viewContext
              )
        else {
            linkedToThisHabitKeys = []
            linkedAnywhereKeys = []
            return
        }

        let allLinksRequest = NSFetchRequest<NSManagedObject>(entityName: linkEntityName)
        let allLinks = (try? viewContext.fetch(allLinksRequest)) ?? []

        linkedAnywhereKeys = Set(allLinks.flatMap { link in
            Array(linkStoredKeys(link))
        })

        let linksForThisHabit = fetchLinks(
            for: habit,
            linkEntityName: linkEntityName,
            linkToHabitKey: linkToHabitKey,
            in: viewContext
        )

        linkedToThisHabitKeys = Set(linksForThisHabit.flatMap { link in
            Array(linkStoredKeys(link))
        })
    }

    private func linkStoredKeys(_ link: NSManagedObject) -> Set<String> {
        ReminderLinkIdentity.storedKeys(link)
    }

    @MainActor
    private func saveLinksAsync() async -> Bool {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            linkSaveError = "Reminders access is unavailable. Allow access in Settings and try again."
            return false
        }
        let chosen = allReminders.filter { selectedKeys.contains(stableIdentifierToStore(for: $0)) }
        guard Set(chosen.map { stableIdentifierToStore(for: $0) }) == selectedKeys else {
            linkSaveError = "Some selected reminders are no longer available. Refresh and try again."
            return false
        }

        do {
            try ReminderLinker.save(chosen, requiredKeys: requiredKeys, habit: habit, in: viewContext)
            HabitCompletionEngine.syncTodayFromReminders(in: viewContext, includeCompleted: true)
            eventKitSyncCoordinator.refreshNow()
            return true
        } catch {
            linkSaveError = "Unable to save reminder links. Your Apple Reminders have not been changed. Please try again."
            return false
        }
    }

    private func stampedUUID(from reminder: EKReminder) -> String? {
        ReminderLinkIdentity.stamp(in: reminder)
    }

    private func fetchLinks(
        for habit: NSManagedObject,
        linkEntityName: String,
        linkToHabitKey: String,
        in context: NSManagedObjectContext
    ) -> [NSManagedObject] {
        let req = NSFetchRequest<NSManagedObject>(entityName: linkEntityName)
        req.predicate = NSPredicate(format: "%K == %@", linkToHabitKey, habit)
        return (try? context.fetch(req)) ?? []
    }

    private func stableIdentifierToStore(for r: EKReminder) -> String {
        ReminderLinkIdentity.identifier(for: r)
    }

    private func findRelationshipKey(
        entityName: String,
        destinationEntityName: String,
        in context: NSManagedObjectContext
    ) -> String? {
        guard let model = context.persistentStoreCoordinator?.managedObjectModel else { return nil }
        guard let entity = model.entitiesByName[entityName] else { return nil }

        for (name, rel) in entity.relationshipsByName {
            if rel.destinationEntity?.name == destinationEntityName {
                return name
            }
        }

        return nil
    }

    private func guessLinkEntityName(in context: NSManagedObjectContext) -> String? {
        guard let model = context.persistentStoreCoordinator?.managedObjectModel else { return nil }

        let common = [
            "ReminderLink",
            "ReminderLinkEntity",
            "HabitReminderLink",
            "HabitLink",
            "ReminderLinkModel"
        ]

        for name in common where model.entitiesByName[name] != nil {
            return name
        }

        return model.entities.first(where: { entity in
            entity.name?.localizedCaseInsensitiveContains("link") == true &&
            entity.relationshipsByName.values.contains(where: { $0.destinationEntity?.name == "Habit" })
        })?.name
    }
}
