import SwiftUI

struct OpenSpaceSheet: View {
    let store: TaskRepository
    let start: Date
    let end: Date
    @Environment(\.dismiss) private var dismiss
    private var proposedStart: Date { store.time.roundedUp(max(start, Date())) }
    private var fittingTasks: [PlannerTask] {
        store.tasks.filter { task in
            !task.completed && store.block(task.id) == nil && task.availableOn <= proposedStart
            && proposedStart.addingTimeInterval(Double(task.durationMin * 60)) <= end
        }.sorted { SchedulingEngine.precedes($0.value, $1.value) }
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("\(store.time.clock(proposedStart)) – \(store.time.clock(end))").font(.title2.weight(.semibold))
                    Text("Choose a thought to place in this gap. Everything else stays where it is.")
                        .font(.subheadline).foregroundStyle(FlowTheme.secondary)
                }
                if fittingTasks.isEmpty {
                    ContentUnavailableView("Nothing queued fits here", systemImage: "tray",
                        description: Text("Capture a shorter task or choose a larger gap. It's also okay to leave this space open."))
                }
                Section("Place a task") {
                    ForEach(fittingTasks) { task in
                        Button { place(task) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(task.title).font(.headline)
                                Text("\(task.durationMin) min\(task.importance ? " · Priority" : "") · Place at \(store.time.clock(proposedStart))")
                                    .font(.caption).foregroundStyle(FlowTheme.secondary)
                            }.padding(.vertical, 6)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(FlowTheme.background)
            .navigationTitle("Make room").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .plannerAlerts(store)
        }
    }
    private func place(_ task: PlannerTask) {
        if store.editTask(task, title: task.title, duration: task.durationMin, dueAt: task.dueAt,
            important: task.importance, energy: task.energy, scheduled: true, start: proposedStart, locked: false) { dismiss() }
    }
}
