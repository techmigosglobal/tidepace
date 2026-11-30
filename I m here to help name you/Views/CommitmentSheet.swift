import SwiftUI

struct CommitmentSheet: View {
    let store: TaskRepository
    let item: TimeConstraint?
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var start: Date
    @State private var end: Date
    @State private var confirmDelete = false
    init(store: TaskRepository, item: TimeConstraint?, initialDate: Date = Date()) {
        self.store = store; self.item = item
        let fallback: Date
        if store.time.calendar.isDateInToday(initialDate) {
            fallback = store.time.roundedUp(Date())
        } else {
            fallback = store.time.at(store.preferences.startMinute, on: initialDate) ?? initialDate
        }
        _title = State(initialValue: item?.title ?? "")
        _start = State(initialValue: item?.start ?? fallback)
        _end = State(initialValue: item?.end ?? fallback.addingTimeInterval(1800))
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label("Life gets a protected place", systemImage: "lock.shield")
                        .font(.headline).foregroundStyle(FlowTheme.ink)
                    Text("Meetings, pickups, and anything that can't move. Replan will always work around these.")
                        .font(.subheadline).foregroundStyle(FlowTheme.secondary)
                }
                Section("Fixed commitment") {
                    TextField("e.g. School pickup", text: $title)
                    DatePicker("Starts", selection: $start, displayedComponents: [.date, .hourAndMinute])
                    DatePicker("Ends", selection: $end, displayedComponents: [.date, .hourAndMinute])
                }
                Section {
                    Label("Local only · No calendar connection", systemImage: "iphone")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                    if let item {
                        Button("Remove commitment", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Remove this commitment?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Remove", role: .destructive) { if store.deleteCommitment(item) { dismiss() } }
                            }
                    }
                }
            }
            .scrollContentBackground(.hidden).background(FlowTheme.background)
            .navigationTitle(item == nil ? "Protect some time" : "Fixed commitment").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }.plannerAlerts(store)
        }
    }
    private func save() {
        if store.saveCommitment(existing: item, title: title, start: start, end: end) { dismiss() }
    }
}
