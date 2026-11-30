import SwiftUI

struct TaskEditorSheet: View {
    let store: TaskRepository
    let task: PlannerTask
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var duration: Int
    @State private var hasDueDate: Bool
    @State private var dueDate: Date
    @State private var important: Bool
    @State private var energy: String
    @State private var scheduled: Bool
    @State private var start: Date
    @State private var locked: Bool
    @State private var confirmDelete = false

    // Intentional edit buffer: changes are persisted only after Save.
    init(store: TaskRepository, task: PlannerTask) {
        self.store = store; self.task = task
        _title = State(initialValue: task.title)
        _duration = State(initialValue: task.durationMin)
        _hasDueDate = State(initialValue: task.dueAt != nil)
        _dueDate = State(initialValue: task.dueAt ?? Date())
        _important = State(initialValue: task.importance)
        _energy = State(initialValue: task.energy)
        let block = store.block(task.id)
        _scheduled = State(initialValue: block != nil)
        let earliest = store.time.at(store.preferences.startMinute, on: max(Date(), task.availableOn)) ?? Date()
        _start = State(initialValue: block?.start ?? store.time.roundedUp(max(earliest, max(Date(), task.availableOn))))
        _locked = State(initialValue: block?.locked ?? false)
    }
    private var isDeferredOrFuture: Bool {
        let todayEnd = store.time.day(Date()).end
        return task.availableOn >= todayEnd || (store.block(task.id)?.start ?? .distantPast) >= todayEnd
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("The thought") {
                    TextField("Task title", text: $title, axis: .vertical)
                    Stepper("\(duration) minutes", value: $duration, in: 5...480, step: 5)
                        .disabled(scheduled && locked)
                    Toggle("Priority", isOn: $important)
                    Picker("Energy preference", selection: $energy) {
                        Text("Any time").tag("Any")
                        Text("High · prefer morning").tag("High")
                        Text("Low · prefer afternoon").tag("Low")
                    }
                }
                dueSection
                scheduleSection
                Section {
                    Button(task.completed ? "Mark unfinished" : "Complete task") { store.toggleComplete(task); dismiss() }
                    if !task.completed && !isDeferredOrFuture {
                        Button("Defer to tomorrow") { if store.deferTask(task) { dismiss() } }
                    }
                    Button("Delete task", role: .destructive) { confirmDelete = true }
                }
            }
            .scrollContentBackground(.hidden).background(FlowTheme.background)
            .navigationTitle("Make it yours").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }
            .plannerAlerts(store)
            .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete task", role: .destructive) { if store.deleteTask(task) { dismiss() } }
            }
        }
    }
    private var dueSection: some View {
        Section {
            Toggle("Due date", isOn: $hasDueDate)
            if hasDueDate { DatePicker("Due by end of", selection: $dueDate, displayedComponents: .date) }
        } footer: { Text("A deadline guides the planner. It never overrides a fixed commitment.") }
    }
    private var scheduleSection: some View {
        Section {
            Toggle("Place on timeline", isOn: $scheduled)
                .disabled(store.block(task.id)?.locked == true && locked)
            if scheduled {
                DatePicker("Start", selection: $start, displayedComponents: [.date, .hourAndMinute])
                    .disabled(locked)
                Text("Ends at \(store.time.clock(start.addingTimeInterval(Double(duration) * 60)))")
                    .font(.caption).foregroundStyle(FlowTheme.secondary)
                Toggle("Lock in place", isOn: $locked)
                if locked {
                    Text("Locked tasks stay put during Replan. Turn off Lock to move, resize, or unschedule.")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                }
            }
            if isDeferredOrFuture {
                Label("Deferred until \(store.time.label(task.availableOn))", systemImage: "arrow.turn.up.right")
                    .font(.subheadline)
                Button("Bring back to Today") { if store.bringToToday(task) { dismiss() } }
            }
        } header: { Text("Your choice of time") }
        footer: { Text("Placements must fit your planning hours and leave other tasks and commitments untouched. Tap Replan for a suggested fit.") }
    }
    private func save() {
        if store.editTask(task, title: title, duration: duration,
            dueAt: hasDueDate ? store.time.endOfDay(dueDate) : nil, important: important,
            energy: energy, scheduled: scheduled, start: start, locked: locked) { dismiss() }
    }
}
