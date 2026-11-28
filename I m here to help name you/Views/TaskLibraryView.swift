import SwiftUI

struct TaskLibraryView: View {
    let store: TaskRepository
    @State private var query = ""
    @State private var filter = "Unscheduled"
    @State private var edited: PlannerTask?
    @State private var capture = false
    private var results: [PlannerTask] {
        store.tasks.filter { task in
            let matches = query.isEmpty || task.title.localizedCaseInsensitiveContains(query)
            let included = filter == "All" || (filter == "Completed" ? task.completed : !task.completed && store.block(task.id) == nil)
            return matches && included
        }.sorted { SchedulingEngine.precedes($0.value, $1.value) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    Picker("Show tasks", selection: $filter) {
                        Text("Unscheduled").tag("Unscheduled")
                        Text("All").tag("All")
                        Text("Completed").tag("Completed")
                    }.pickerStyle(.segmented)
                    if results.isEmpty {
                        ContentUnavailableView(query.isEmpty ? "Space for a new thought" : "No matching thoughts",
                            systemImage: "tray", description: Text("Capture something, or choose a different view."))
                    }
                    ForEach(results) { task in libraryRow(task) }
                }.padding(22)
            }
            .background(FlowTheme.background).navigationTitle("Inbox")
            .searchable(text: $query, prompt: "Find a thought")
            .toolbar { Button { capture = true } label: { Image(systemName: "plus") }.accessibilityLabel("Capture a task") }
            .sheet(item: $edited) { TaskEditorSheet(store: store, task: $0) }
            .sheet(isPresented: $capture) { CaptureSheet(store: store) }
            .plannerAlerts(store)
        }
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("A place to put it down", systemImage: "leaf").font(.title2.weight(.semibold))
            Text("\(store.tasks.filter { !$0.completed && store.block($0.id) == nil }.count) thoughts waiting for a time. Nothing needs a folder.")
                .font(.subheadline).foregroundStyle(FlowTheme.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).flowCard(FlowTheme.sage)
    }
    private func libraryRow(_ task: PlannerTask) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            QueueRow(store: store, task: task) { edited = task }
            if task.completed {
                Label("Completed", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(FlowTheme.secondary).padding(.leading, 18)
            }
        }
    }
}

struct UpcomingView: View {
    let store: TaskRepository
    @State private var date = Date()
    @State private var edited: PlannerTask?
    @State private var commitment: TimeConstraint?
    private var day: DateInterval { store.time.day(date) }
    private var tasks: [PlannerTask] {
        store.tasks.filter { task in
            if let block = store.block(task.id) { return DayTime.overlaps(DateInterval(start: block.start, end: block.end), day) }
            let target: Date? = task.availableOn > .distantPast ? task.availableOn : task.dueAt
            return target.map { day.contains($0) && $0 < day.end } ?? false
        }.sorted { (store.block($0.id)?.start ?? .distantFuture) < (store.block($1.id)?.start ?? .distantFuture) }
    }
    private var commitments: [TimeConstraint] {
        store.constraints.filter { DayTime.overlaps(DateInterval(start: $0.start, end: $0.end), day) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    dateNavigation
                    DatePicker("Choose day", selection: $date, displayedComponents: .date).datePickerStyle(.compact)
                    summary
                    if tasks.isEmpty && commitments.isEmpty {
                        ContentUnavailableView("A little breathing room", systemImage: "sun.horizon",
                            description: Text("No tasks or commitments on this day. Choose a task in Inbox to place it here."))
                    }
                    ForEach(commitments) { item in commitmentRow(item) }
                    ForEach(tasks) { task in QueueRow(store: store, task: task) { edited = task } }
                }.padding(22)
            }
            .background(FlowTheme.background).navigationTitle("Upcoming")
            .toolbar { Button("Today") { date = Date() } }
            .sheet(item: $edited) { TaskEditorSheet(store: store, task: $0) }
            .sheet(item: $commitment) { CommitmentSheet(store: store, item: $0) }
            .plannerAlerts(store)
        }
    }
    private var dateNavigation: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Previous day")
            Spacer()
            Text(store.time.label(date)).font(.title2.bold()).foregroundStyle(FlowTheme.ink)
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Next day")
        }
    }
    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(tasks.count) tasks · \(commitments.count) commitments").font(.headline)
            Text("Scheduled times are deliberate. Deferred tasks stay in the queue until you choose a time.")
                .font(.subheadline).foregroundStyle(FlowTheme.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).flowCard(FlowTheme.sage)
    }
    private func commitmentRow(_ item: TimeConstraint) -> some View {
        Button { commitment = item } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(item.title, systemImage: "lock.fill").font(.headline)
                Text("\(store.time.clock(item.start)) – \(store.time.clock(item.end))").font(.subheadline)
            }.frame(maxWidth: .infinity, alignment: .leading).flowCard(FlowTheme.peach)
        }.buttonStyle(.plain)
    }
    private func move(_ amount: Int) { date = store.time.calendar.date(byAdding: .day, value: amount, to: date) ?? date }
}
