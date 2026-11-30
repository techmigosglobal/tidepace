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
            let included: Bool
            switch filter {
            case "Unscheduled": included = !task.completed && store.block(task.id) == nil
            case "Scheduled": included = !task.completed && store.block(task.id) != nil
            case "Completed": included = task.completed
            default: included = true
            }
            return matches && included
        }.sorted { SchedulingEngine.precedes($0.value, $1.value) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    Picker("Show tasks", selection: $filter) {
                        Text("Queue").tag("Unscheduled")
                        Text("Scheduled").tag("Scheduled")
                        Text("All").tag("All")
                        Text("Done").tag("Completed")
                    }.pickerStyle(.segmented)
                    if results.isEmpty {
                        ContentUnavailableView {
                            Label(query.isEmpty ? "Space for a new thought" : "No matching thoughts", systemImage: "tray")
                        } description: {
                            Text("Capture something, or choose a different view.")
                        } actions: {
                            if query.isEmpty {
                                Button("Capture a thought") { capture = true }.buttonStyle(.borderedProminent)
                            }
                        }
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
    @State private var addingCommitment = false
    @State private var capturing = false
    private var day: DateInterval { store.time.day(date) }
    private var quickDays: [Date] {
        let start = store.time.calendar.startOfDay(for: Date())
        return (0..<7).compactMap { store.time.calendar.date(byAdding: .day, value: $0, to: start) }
    }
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
                    dayStrip
                    DatePicker("Choose day", selection: $date, displayedComponents: .date).datePickerStyle(.compact)
                    summary
                    if tasks.isEmpty && commitments.isEmpty {
                        ContentUnavailableView {
                            Label("A little breathing room", systemImage: "sun.horizon")
                        } description: {
                            Text("No tasks or commitments on this day. Add one here, or bring a thought from Inbox.")
                        } actions: {
                            HStack(spacing: 12) {
                                Button("Add commitment") { addingCommitment = true }.buttonStyle(.bordered)
                                Button("Capture thought") { capturing = true }.buttonStyle(.borderedProminent)
                            }
                        }
                    }
                    ForEach(commitments) { item in commitmentRow(item) }
                    ForEach(tasks) { task in QueueRow(store: store, task: task) { edited = task } }
                }.padding(22)
            }
            .background(FlowTheme.background).navigationTitle("Upcoming")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Today") { date = Date() }
                        .disabled(store.time.calendar.isDateInToday(date))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add fixed commitment", systemImage: "lock.fill") { addingCommitment = true }
                        Button("Capture thought", systemImage: "plus") { capturing = true }
                    } label: {
                        Image(systemName: "plus")
                    }.accessibilityLabel("Add to \(store.time.label(date))")
                }
            }
            .sheet(item: $edited) { TaskEditorSheet(store: store, task: $0) }
            .sheet(item: $commitment) { CommitmentSheet(store: store, item: $0) }
            .sheet(isPresented: $addingCommitment) { CommitmentSheet(store: store, item: nil, initialDate: date) }
            .sheet(isPresented: $capturing) { CaptureSheet(store: store, initialDate: date) }
            .plannerAlerts(store)
        }
    }
    private var dayStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(quickDays, id: \.self) { dayDate in
                    let selected = store.time.calendar.isDate(dayDate, inSameDayAs: date)
                    let busy = hasItems(on: dayDate)
                    Button { date = dayDate } label: {
                        VStack(spacing: 4) {
                            Text(dayDate, format: .dateTime.weekday(.abbreviated))
                                .font(.caption2.weight(.semibold))
                            Text(dayDate, format: .dateTime.day())
                                .font(.subheadline.weight(.bold))
                            Circle().fill(busy ? (selected ? FlowTheme.background : FlowTheme.amber) : Color.clear)
                                .frame(width: 5, height: 5)
                        }
                        .frame(width: 46, height: 58)
                        .foregroundStyle(selected ? FlowTheme.background : FlowTheme.ink)
                        .background(selected ? FlowTheme.ink : FlowTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    private func hasItems(on dayDate: Date) -> Bool {
        let interval = store.time.day(dayDate)
        if store.constraints.contains(where: { DayTime.overlaps(DateInterval(start: $0.start, end: $0.end), interval) }) { return true }
        return store.tasks.contains { task in
            if let block = store.block(task.id) { return DayTime.overlaps(DateInterval(start: block.start, end: block.end), interval) }
            let target: Date? = task.availableOn > .distantPast ? task.availableOn : task.dueAt
            return target.map { interval.contains($0) && $0 < interval.end } ?? false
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
