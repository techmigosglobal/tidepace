import SwiftUI

struct CaptureSheet: View {
    @Bindable var store: TaskRepository
    let initialDate: Date?
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var durationOverride: Int?
    @State private var dueOverride: Date?
    @State private var clearDue = false
    @State private var dateEditor = false
    @State private var important = false
    @State private var energy = "Any"
    @State private var details = false
    @State private var availableOnDate: Date?

    init(store: TaskRepository, initialDate: Date? = nil) {
        self.store = store
        self.initialDate = initialDate
        let futureDay = initialDate.flatMap { date -> Date? in
            let dayStart = store.time.calendar.startOfDay(for: date)
            return dayStart >= store.time.day(Date()).end ? dayStart : nil
        }
        _availableOnDate = State(initialValue: futureDay)
    }
    private var parsed: TaskDraft {
        CaptureParser.capture(text, defaultDuration: store.preferences.defaultDuration, time: store.time)
    }
    private var duration: Int { durationOverride ?? parsed.duration }
    private var due: Date? { clearDue ? nil : (dueOverride ?? parsed.dueAt) }
    private var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    intro
                    captureField
                    interpretations
                    if let availableOnDate {
                        HStack(spacing: 8) {
                            Label("Queued for \(store.time.label(availableOnDate))", systemImage: "calendar.badge.clock")
                                .font(.caption.weight(.medium)).foregroundStyle(FlowTheme.ink)
                            Spacer()
                            Button("Move to Today") { self.availableOnDate = nil }
                                .font(.caption.weight(.semibold))
                        }.flowCard(FlowTheme.sage)
                    }
                    if dateEditor { dateCorrection }
                    if !parsed.unresolvedFields.isEmpty { warnings }
                    optionalDetails
                    if canSave {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("WILL SAVE AS").font(.caption2.weight(.semibold)).foregroundStyle(FlowTheme.secondary)
                            Text(parsed.title).font(.headline)
                            Text("Added to your queue. A due date is not a scheduled start.")
                                .font(.caption).foregroundStyle(FlowTheme.secondary)
                        }
                    }
                }.padding(24)
            }
            .background(FlowTheme.background).navigationTitle("Quick capture").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.semibold).disabled(!canSave)
                }
            }
            .safeAreaInset(edge: .bottom) {
                SaveAction(title: "Save thought", enabled: canSave, action: save)
                    .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 8)
                    .background(.ultraThinMaterial)
            }
            .plannerAlerts(store).onAppear { focused = true }
        }.presentationDetents([.large]).presentationDragIndicator(.visible)
    }
    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Get it out of your head.").font(.title2.weight(.semibold)).foregroundStyle(FlowTheme.ink)
            Text("No lists, labels, or perfect plans required.").font(.subheadline).foregroundStyle(FlowTheme.secondary)
        }
    }
    private var captureField: some View {
        TextField("e.g. Send the proposal tomorrow 30 min", text: $text, axis: .vertical)
            .font(.title3).lineLimit(2...4).padding(20).background(FlowTheme.surface, in: RoundedRectangle(cornerRadius: 22))
            .focused($focused).submitLabel(.done).onSubmit(save).accessibilityIdentifier("captureInput")
            .onChange(of: text) { oldValue, newValue in
                if newValue.count == oldValue.count + 1, newValue.last == "\n" {
                    text = String(newValue.dropLast())
                    if canSave { save() } else { focused = false }
                }
            }
    }
    private var interpretations: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { durationChip; dueChip; priorityChip }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) { durationChip; dueChip }
                priorityChip
            }
        }
    }
    private var priorityChip: some View {
        Button { important.toggle() } label: {
            Label(important ? "Priority" : "Normal", systemImage: important ? "flag.fill" : "flag")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(important ? FlowTheme.amber : FlowTheme.ink)
                .padding(12).background(important ? FlowTheme.peach : FlowTheme.surface, in: Capsule())
        }.accessibilityLabel(important ? "Remove priority" : "Mark as priority")
    }
    private var durationChip: some View {
        Menu {
            ForEach([10, 15, 25, 30, 45, 60, 90, 120], id: \.self) { minutes in
                Button("\(minutes) minutes") { durationOverride = minutes }
            }
        } label: {
            Label("\(duration) min", systemImage: "clock").font(.subheadline.weight(.medium))
                .padding(12).background(FlowTheme.sage, in: Capsule())
        }.accessibilityLabel("Edit duration, \(duration) minutes")
    }
    private var dueChip: some View {
        Button { focused = false; dateEditor.toggle() } label: {
            Label(due.map { "Due \(store.time.label($0))" } ?? "No due date", systemImage: "calendar")
                .font(.subheadline.weight(.medium)).padding(12).background(FlowTheme.peach, in: Capsule())
        }.accessibilityLabel("Edit due date")
    }
    private var dateCorrection: some View {
        VStack(spacing: 12) {
            DatePicker("Due by end of", selection: Binding(
                get: { due ?? Date() }, set: { dueOverride = store.time.endOfDay($0); clearDue = false }), displayedComponents: .date)
            HStack {
                Button("Today") { dueOverride = store.time.endOfDay(Date()); clearDue = false }
                Button("Tomorrow") { dueOverride = store.time.endOfDay(store.time.nextDay()); clearDue = false }
                Spacer()
                Button("Clear") { dueOverride = nil; clearDue = true }
            }.font(.subheadline)
        }.flowCard()
    }
    private var warnings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("A little review needed", systemImage: "info.circle").font(.subheadline.weight(.semibold))
            ForEach(parsed.unresolvedFields, id: \.self) { Text($0).font(.caption) }
        }.foregroundStyle(FlowTheme.amber).flowCard(FlowTheme.peach)
    }
    private var optionalDetails: some View {
        DisclosureGroup("A few details (optional)", isExpanded: $details) {
            VStack(spacing: 16) {
                Toggle("Make this a priority", isOn: $important)
                Picker("Energy", selection: $energy) {
                    Text("Any").tag("Any"); Text("High · morning").tag("High"); Text("Low · afternoon").tag("Low")
                }
                Stepper("Duration: \(duration) min", value: Binding(get: { duration }, set: { durationOverride = $0 }), in: 5...480, step: 5)
            }.padding(.top, 16).font(.subheadline)
        }.flowCard()
    }
    private func save() {
        var draft = parsed
        draft.duration = duration; draft.dueAt = due
        if store.capture(draft, important: important, energy: energy, availableOn: availableOnDate ?? .distantPast) { dismiss() }
    }
}
