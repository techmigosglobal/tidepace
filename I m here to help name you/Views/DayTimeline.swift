import SwiftUI

private struct TimelineEntry: Identifiable {
    let id: String
    let start: Date
    let end: Date
    var task: PlannerTask?
    var commitment: TimeConstraint?
}

struct DayTimeline: View {
    let store: TaskRepository
    let editTask: (PlannerTask) -> Void
    let editCommitment: (TimeConstraint) -> Void
    let selectGap: (Date, Date) -> Void
    private var entries: [TimelineEntry] {
        var items = store.todayBlocks.compactMap { block -> TimelineEntry? in
            guard let task = store.task(block.taskId) else { return nil }
            return TimelineEntry(id: "task-\(task.id)", start: block.start, end: block.end, task: task)
        }
        items += store.todayConstraints.map {
            TimelineEntry(id: "fixed-\($0.id)", start: $0.start, end: $0.end, commitment: $0)
        }
        if let hours = store.time.bounds(on: Date(), start: store.preferences.startMinute, end: store.preferences.endMinute) {
            let occupied = items.map { DateInterval(start: $0.start, end: $0.end) }
            let gaps = SchedulingEngine.freeIntervals(in: hours, occupied: occupied, after: Date())
            items += gaps.map { TimelineEntry(id: "gap-\($0.start.timeIntervalSince1970)", start: $0.start, end: $0.end) }
        }
        return items.sorted { $0.start < $1.start }
    }
    var body: some View {
        VStack(spacing: 14) {
            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("The rest of today is yours.").font(.headline).foregroundStyle(FlowTheme.ink)
                    Text("No remaining planning time. Capture a thought for later, or extend your day settings.")
                        .font(.subheadline).foregroundStyle(FlowTheme.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).flowCard()
            }
            ForEach(entries) { entry in timelineRow(entry) }
            if !SchedulingEngine.conflicts(in: entries.filter { $0.task != nil || $0.commitment != nil }.map { DateInterval(start: $0.start, end: $0.end) }).isEmpty {
                Label("Some blocks overlap. Tap a block to adjust it.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(FlowTheme.amber)
            }
        }
    }
    private func timelineRow(_ entry: TimelineEntry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .trailing, spacing: 5) {
                Text(store.time.clock(entry.start)).font(.caption.weight(.semibold)).foregroundStyle(FlowTheme.ink)
                Text(store.time.clock(entry.end)).font(.caption2).foregroundStyle(FlowTheme.secondary)
            }.frame(width: 67, alignment: .trailing).padding(.top, 16)
            if let task = entry.task { taskCard(task, entry: entry) }
            else if let item = entry.commitment { commitmentCard(item) }
            else { gapCard(entry) }
        }
    }
    private func taskCard(_ task: PlannerTask, entry: TimelineEntry) -> some View {
        HStack(spacing: 9) {
            Button { store.toggleComplete(task) } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.title2).frame(width: 36, height: 44)
            }.accessibilityLabel("\(task.completed ? "Mark unfinished" : "Complete") \(task.title)")
            Button { editTask(task) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(task.title).font(.subheadline.weight(.semibold)).strikethrough(task.completed)
                        .foregroundStyle(task.completed ? FlowTheme.secondary : FlowTheme.ink)
                    Label("\(task.durationMin) min\(store.block(task.id)?.locked == true ? " · Locked" : " · Flexible")",
                          systemImage: store.block(task.id)?.locked == true ? "lock" : "clock")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                    if entry.end < Date() && !task.completed {
                        Text("Still worth making room for").font(.caption2).foregroundStyle(FlowTheme.amber)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            TaskActions(store: store, task: task) { editTask(task) }
        }.padding(12).background(FlowTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay(alignment: .leading) { Capsule().fill(FlowTheme.ink).frame(width: 3, height: 34) }
    }
    private func commitmentCard(_ item: TimeConstraint) -> some View {
        Button { editCommitment(item) } label: {
            HStack(spacing: 12) {
                Image(systemName: "lock.fill").font(.subheadline).foregroundStyle(FlowTheme.amber)
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("Fixed commitment · Local").font(.caption).foregroundStyle(FlowTheme.secondary)
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading).flowCard(FlowTheme.peach)
        }.buttonStyle(.plain).accessibilityHint("Edit this protected commitment")
    }
    private func gapCard(_ entry: TimelineEntry) -> some View {
        Button { selectGap(entry.start, entry.end) } label: {
            HStack(spacing: 10) {
                Image(systemName: "wind").foregroundStyle(FlowTheme.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Open space").font(.subheadline.weight(.medium)).foregroundStyle(FlowTheme.ink)
                    Text("\(Int(entry.end.timeIntervalSince(entry.start) / 60)) min · Tap to make room")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "plus").foregroundStyle(FlowTheme.ink)
            }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
                .overlay { RoundedRectangle(cornerRadius: 20).stroke(FlowTheme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4])) }
        }.buttonStyle(.plain).accessibilityHint("Choose an unscheduled task for this gap")
    }
}

struct QueueRow: View {
    let store: TaskRepository
    let task: PlannerTask
    let edit: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Button { store.toggleComplete(task) } label: {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle").font(.title2).frame(width: 40, height: 44)
            }.accessibilityLabel("\(task.completed ? "Mark unfinished" : "Complete") \(task.title)")
            Button(action: edit) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(task.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(metadata).font(.caption).foregroundStyle(FlowTheme.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
            TaskActions(store: store, task: task, edit: edit)
        }.padding(14).background(FlowTheme.surface, in: RoundedRectangle(cornerRadius: 20))
    }
    private var metadata: String {
        var text = "\(task.durationMin) min"
        if task.importance { text += " · Priority" }
        if task.energy != "Any" { text += " · \(task.energy)" }
        if let block = store.block(task.id) { text += " · \(store.time.label(block.start)), \(store.time.clock(block.start))" }
        else if task.availableOn >= store.time.day(Date()).end { text += " · \(store.time.label(task.availableOn))" }
        else if let due = task.dueAt { text += " · Due \(store.time.label(due))" }
        else { text += " · Whenever it fits" }
        return text
    }
}

struct TaskActions: View {
    let store: TaskRepository
    let task: PlannerTask
    let edit: () -> Void
    @State private var confirmDelete = false
    var body: some View {
        Menu {
            Button("Edit or move", systemImage: "pencil", action: edit)
            Button(task.completed ? "Mark unfinished" : "Complete", systemImage: "checkmark") { store.toggleComplete(task) }
            if !task.completed {
                if let block = store.block(task.id) {
                    Button(block.locked ? "Unlock" : "Lock in place", systemImage: block.locked ? "lock.open" : "lock") { store.toggleLock(task) }
                }
                if task.availableOn >= store.time.day(Date()).end || (store.block(task.id)?.start ?? .distantPast) >= store.time.day(Date()).end {
                    Button("Bring to Today", systemImage: "sun.max") { store.bringToToday(task) }
                } else {
                    Button("Defer to tomorrow", systemImage: "arrow.turn.up.right") { _ = store.deferTask(task) }
                }
            }
            Button("Delete task", systemImage: "trash", role: .destructive) { confirmDelete = true }
        } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
        .accessibilityLabel("Actions for \(task.title)")
        .confirmationDialog("Delete this task?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete task", role: .destructive) { _ = store.deleteTask(task) }
        }
    }
}
