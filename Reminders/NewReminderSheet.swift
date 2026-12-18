import SwiftUI
import EventKit
import UIKit

struct NewReminderSheet: View {
    let eventStore: EKEventStore
    let habitName: String
    let initialCalendarID: String?
    let existingReminder: EKReminder?
    let onSave: (EKReminder, Bool) -> Void

    @Environment(\.dismiss) private var dismiss

    @StateObject private var form: ReminderFormModel
    @StateObject private var accessCoordinator = ReminderAccessCoordinator()

    @State private var calendars: [EKCalendar] = []
    @State private var showingNewList = false
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var hasAttemptedAccessRequest = false

    init(
        eventStore: EKEventStore,
        habitName: String,
        initialCalendarID: String?,
        existingReminder: EKReminder? = nil,
        existingIsRequiredForGreenSquare: Bool = true,
        onSave: @escaping (EKReminder, Bool) -> Void
    ) {
        self.eventStore = eventStore
        self.habitName = habitName
        self.initialCalendarID = initialCalendarID
        self.existingReminder = existingReminder
        self.onSave = onSave

        if let existingReminder {
            _form = StateObject(
                wrappedValue: ReminderFormModel(
                    reminder: existingReminder,
                    isRequiredForGreenSquare: existingIsRequiredForGreenSquare
                )
            )
        } else {
            _form = StateObject(
                wrappedValue: ReminderFormModel(
                    title: "",
                    notes: "",
                    selectedCalendarID: initialCalendarID,
                    isRequiredForGreenSquare: true,
                    hasDueDate: false,
                    dueDate: .now,
                    repeatConfiguration: ReminderRepeatConfiguration(
                        kind: .daily,
                        dayInterval: 2,
                        selectedWeekdays: [.monday]
                    )
                )
            )
        }
    }

    private var isEditing: Bool {
        existingReminder != nil || form.isEditing
    }

    private var selectedCalendar: EKCalendar? {
        guard let id = form.selectedCalendarID else { return nil }
        return calendars.first(where: { $0.calendarIdentifier == id })
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(isEditing ? "Edit Reminder" : "New Reminder")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }

                    if accessCoordinator.accessState == .authorized {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(isSaving ? (isEditing ? "Updating…" : "Saving…") : (isEditing ? "Update" : "Save")) {
                                Task { await save() }
                            }
                            .disabled(
                                isSaving ||
                                !form.isValid ||
                                selectedCalendar == nil
                            )
                        }
                    }
                }
                .task {
                    await prepareReminderAccessAndData()
                }
                .sheet(isPresented: $showingNewList) {
                    NewReminderListSheet(eventStore: eventStore, preferredCalendarID: form.selectedCalendarID) { list in
                        calendars = ReminderListStore.editableLists(in: eventStore)
                        form.selectedCalendarID = list.calendarIdentifier
                    }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch accessCoordinator.accessState {
        case .authorized:
            Form {
                reminderSection
                whereSection
                scheduleSection

                if let msg = errorMessage {
                    Section {
                        Text(msg)
                            .foregroundStyle(.red)
                    }
                }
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

    // MARK: - Sections

    private var reminderSection: some View {
        Section("Reminder") {
            TextField("Title", text: $form.title)
                .textInputAutocapitalization(.sentences)

            Toggle("Required for green square", isOn: $form.isRequiredForGreenSquare)
        }
    }

    private var whereSection: some View {
        Section("Where") {
            Button {
                showingNewList = true
            } label: {
                Label("New List…", systemImage: "plus")
            }
            if calendars.isEmpty {
                Text("No editable lists. Create a list to get started.")
                    .foregroundStyle(.secondary)
            } else {
                Picker("List", selection: calendarSelectionBinding) {
                    ForEach(calendars, id: \.calendarIdentifier) { cal in
                        Text(cal.title).tag(Optional(cal.calendarIdentifier))
                    }
                }
            }
        }
    }

    private var scheduleSection: some View {
        Section("Schedule") {
            if isEditing {
                Text("Existing dates and repeat rules are preserved unless you change their controls. Changing Repeat replaces the original schedule, including custom rules and end dates.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Toggle("Set due time", isOn: $form.hasDueDate)

            if form.hasDueDate {
                DatePicker(
                    "Time",
                    selection: $form.dueDate,
                    displayedComponents: .hourAndMinute
                )
            }

            Picker("Repeat", selection: $form.repeatConfiguration.kind) {
                ForEach(ReminderRepeatKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }

            switch form.repeatConfiguration.kind {
            case .none, .daily:
                EmptyView()

            case .everyXDays:
                Stepper(
                    value: everyXDaysBinding,
                    in: 2...365
                ) {
                    Text("Every \(form.repeatConfiguration.dayInterval) day\(form.repeatConfiguration.dayInterval == 1 ? "" : "s")")
                }

            case .weekly:
                weeklyPickerView

                if !form.weeklySelectionIsValid {
                    Text("Choose at least one weekday.")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

            case .monthly:
                Text("Repeats monthly")
                    .foregroundStyle(.secondary)

            case .yearly:
                Text("Repeats yearly")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var weeklyPickerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Days")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 8) {
                ForEach(ReminderWeekday.allCases) { day in
                    Button {
                        form.toggleWeekday(day)
                    } label: {
                        Text(day.shortTitle)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                form.repeatConfiguration.selectedWeekdays.contains(day)
                                ? Color.accentColor.opacity(0.18)
                                : Color.secondary.opacity(0.10)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Bindings

    private var calendarSelectionBinding: Binding<String?> {
        Binding(
            get: {
                form.selectedCalendarID ?? calendars.first?.calendarIdentifier
            },
            set: { newID in
                form.selectedCalendarID = newID
            }
        )
    }

    private var everyXDaysBinding: Binding<Int> {
        Binding(
            get: {
                max(2, form.repeatConfiguration.dayInterval)
            },
            set: { newValue in
                form.repeatConfiguration.dayInterval = max(2, newValue)
            }
        )
    }

    // MARK: - Access + EventKit

    private func prepareReminderAccessAndData() async {
        accessCoordinator.refreshStatus()

        if accessCoordinator.accessState == .unknown && !hasAttemptedAccessRequest {
            hasAttemptedAccessRequest = true
            await accessCoordinator.requestAccess()
        }

        accessCoordinator.refreshStatus()

        guard accessCoordinator.accessState == .authorized else {
            await MainActor.run {
                calendars = []
                errorMessage = nil
            }
            return
        }

        await loadCalendars()
    }

    private func loadCalendars() async {
        let cals = ReminderListStore.editableLists(in: eventStore)

        let systemDefaultID = eventStore.defaultCalendarForNewReminders()?.calendarIdentifier
        let existingReminderCalendarID = existingReminder?.calendar.calendarIdentifier

        let resolvedCalendarID =
            cals.first(where: { $0.calendarIdentifier == existingReminderCalendarID })?.calendarIdentifier
            ?? cals.first(where: { $0.calendarIdentifier == initialCalendarID })?.calendarIdentifier
            ?? cals.first(where: { $0.calendarIdentifier == systemDefaultID })?.calendarIdentifier
            ?? cals.first(where: { $0.allowsContentModifications })?.calendarIdentifier
            ?? cals.first?.calendarIdentifier

        await MainActor.run {
            calendars = cals

            if form.selectedCalendarID == nil {
                form.selectedCalendarID = resolvedCalendarID
            }
        }
    }

    private func effectiveDueDateComponents() -> DateComponents? {
        let calendar = Calendar.current

        if form.hasDueDate {
            return calendar.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: form.dueDate
            )
        }

        if form.repeatConfiguration.makeRecurrenceRule() != nil {
            return calendar.dateComponents(
                [.year, .month, .day],
                from: form.dueDate
            )
        }

        return nil
    }

    private func save() async {
        guard let calendar = selectedCalendar else { return }
        guard form.isValid else { return }

        await MainActor.run {
            isSaving = true
            errorMessage = nil
        }

        defer {
            Task { @MainActor in
                isSaving = false
            }
        }

        do {
            let reminder = existingReminder ?? EKReminder(eventStore: eventStore)

            reminder.calendar = calendar
            reminder.title = form.trimmedTitle

            if form.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if existingReminder == nil {
                    reminder.notes = "Created by HabitSquares for habit: \(habitName)"
                }
            } else {
                reminder.notes = form.notes
            }

            if existingReminder == nil {
                reminder.dueDateComponents = effectiveDueDateComponents()
                reminder.recurrenceRules = [form.repeatConfiguration.makeRecurrenceRule()].compactMap { $0 }
            } else {
                form.applySchedule(to: reminder)
            }

            try eventStore.save(reminder, commit: true)

            await MainActor.run {
                onSave(reminder, form.isRequiredForGreenSquare)
                dismiss()
            }
        } catch {
            await MainActor.run {
                errorMessage = "Couldn’t save reminder: \(error.localizedDescription)"
            }
        }
    }
}


@MainActor
enum ReminderListStore {
    enum CreationError: LocalizedError {
        case emptyName, accessUnavailable, accountUnavailable

        var errorDescription: String? {
            switch self {
            case .emptyName: return "Enter a name for your list."
            case .accessUnavailable: return "Allow full Reminders access in Settings, then try again."
            case .accountUnavailable: return "That Reminders account is no longer available. Choose another account."
            }
        }
    }

    static func editableLists(in store: EKEventStore) -> [EKCalendar] {
        store.calendars(for: .reminder).filter(\.allowsContentModifications)
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    static func accounts(in store: EKEventStore) -> [EKSource] {
        let writableSources = Set(editableLists(in: store).map { $0.source.sourceIdentifier })
        return store.sources.filter { source in
            guard !source.isDelegate else { return false }
            if writableSources.contains(source.sourceIdentifier) { return true }
            switch source.sourceType {
            case .local, .calDAV, .exchange, .mobileMe: return true
            default: return false
            }
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    static func create(title: String, sourceID: String?, in store: EKEventStore) throws -> EKCalendar {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw CreationError.emptyName }
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            throw CreationError.accessUnavailable
        }
        guard let source = accounts(in: store).first(where: { $0.sourceIdentifier == sourceID }) else {
            throw CreationError.accountUnavailable
        }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = title
        list.source = source
        list.cgColor = UIColor.systemGreen.cgColor
        try store.saveCalendar(list, commit: true)
        return list
    }
}

struct NewReminderListSheet: View {
    let eventStore: EKEventStore
    let preferredCalendarID: String?
    let onCreate: (EKCalendar) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var accounts: [EKSource] = []
    @State private var selectedSourceID: String?
    @State private var saving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("List name", text: $name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                        .onSubmit { createList() }
                }
                Section {
                    if accounts.isEmpty {
                        Text("No Reminders accounts are available. Add an account with Reminders enabled in Settings.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Account", selection: $selectedSourceID) {
                            ForEach(accounts, id: \.sourceIdentifier) { source in
                                Text(source.title).tag(Optional(source.sourceIdentifier))
                            }
                        }
                    }
                } footer: {
                    Text("This list will also appear in Apple Reminders.")
                }
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle("New List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Creating…" : "Create List", action: createList)
                        .disabled(saving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedSourceID == nil)
                }
            }
            .interactiveDismissDisabled(saving)
            .task {
                accounts = ReminderListStore.accounts(in: eventStore)
                let preferred = preferredCalendarID.flatMap { eventStore.calendar(withIdentifier: $0)?.source.sourceIdentifier }
                    ?? eventStore.defaultCalendarForNewReminders()?.source.sourceIdentifier
                selectedSourceID = accounts.first(where: { $0.sourceIdentifier == preferred })?.sourceIdentifier
                    ?? accounts.first?.sourceIdentifier
            }
        }
    }

    private func createList() {
        guard !saving, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              selectedSourceID != nil else { return }
        saving = true
        defer { saving = false }
        do {
            let list = try ReminderListStore.create(title: name, sourceID: selectedSourceID, in: eventStore)
            onCreate(list)
            dismiss()
        } catch {
            errorMessage = "Couldn’t create the list: \(error.localizedDescription)"
        }
    }
}
