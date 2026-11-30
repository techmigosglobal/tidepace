import SwiftUI

struct DaySettingsSheet: View {
    let store: TaskRepository
    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var end: Date
    @State private var duration: Int
    init(store: TaskRepository) {
        self.store = store
        _start = State(initialValue: store.time.at(store.preferences.startMinute, on: Date()) ?? Date())
        _end = State(initialValue: store.time.at(store.preferences.endMinute, on: Date()) ?? Date())
        _duration = State(initialValue: store.preferences.defaultDuration)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Make room. Keep some space.").font(.title2.weight(.semibold)).foregroundStyle(FlowTheme.ink)
                        Text("Smart defaults, shaped around your real day.").font(.subheadline).foregroundStyle(FlowTheme.secondary)
                    }.padding(.vertical, 8)
                }
                Section("Quick starting points") {
                    Button("Workday · 9 AM to 5 PM") { setHours(540, 1020) }
                    Button("Evening · 5 PM to 11:45 PM") { setHours(1020, 1425) }
                }
                Section {
                    DatePicker("Day begins", selection: $start, displayedComponents: .hourAndMinute)
                    DatePicker("Day ends", selection: $end, displayedComponents: .hourAndMinute)
                } header: { Text("Planning hours") }
                footer: { Text("New suggestions stay inside these hours. Existing tasks won't move until you review and accept a new plan.") }
                Section {
                    Stepper("\(duration) minutes", value: $duration, in: 5...240, step: 5)
                } header: { Text("Default task duration") }
                footer: { Text("Only used when you don't give a duration. Every task can be edited later.") }
                Section("Local ownership") {
                    Label("No account. No AI required.", systemImage: "checkmark.shield")
                    LabeledContent("Time zone", value: TimeZone.current.identifier.replacingOccurrences(of: "_", with: " "))
                        .font(.subheadline)
                    Text("Times follow your iPhone's time zone. Fixed commitments keep their actual intervals if you travel.")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                }
            }
            .scrollContentBackground(.hidden).background(FlowTheme.background)
            .navigationTitle("Your day, your rules").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).fontWeight(.semibold) }
            }.plannerAlerts(store)
        }
    }
    private func setHours(_ a: Int, _ b: Int) {
        start = store.time.at(a, on: Date()) ?? start
        end = store.time.at(b, on: Date()) ?? end
    }
    private func save() {
        let calendar = store.time.calendar
        let a = calendar.component(.hour, from: start) * 60 + calendar.component(.minute, from: start)
        let b = calendar.component(.hour, from: end) * 60 + calendar.component(.minute, from: end)
        if store.updatePreferences(start: a, end: b, duration: duration) { dismiss() }
    }
}
