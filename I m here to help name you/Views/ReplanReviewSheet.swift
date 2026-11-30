import SwiftUI

struct ReplanReviewSheet: View {
    let store: TaskRepository
    let proposal: ScheduleProposal
    @Environment(\.dismiss) private var dismiss
    @State private var changes: [ProposalChange]
    @State private var selected: Set<UUID>
    @State private var expanded: UUID?
    init(store: TaskRepository, proposal: ScheduleProposal) {
        self.store = store; self.proposal = proposal
        _changes = State(initialValue: proposal.changes)
        _selected = State(initialValue: Set(proposal.changes.map(\.taskId)))
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    intro
                    if changes.isEmpty { noChanges }
                    ForEach(changes) { change in changeCard(change) }
                    if !proposal.issues.isEmpty { issues }
                    Text("Nothing moves until you approve. You can undo the last accepted schedule change, even after reopening Tidepace.")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                }.padding(22)
            }
            .background(FlowTheme.background).navigationTitle("A fresh plan").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) { approvalBar }
            .plannerAlerts(store)
        }
    }
    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            FlowBadge(text: "YOU'RE IN CONTROL")
            Text("Same day.\nA softer landing.").font(.largeTitle.weight(.semibold)).foregroundStyle(FlowTheme.ink)
            Text("\(changes.count) suggested \(changes.count == 1 ? "change" : "changes"). Locked tasks, completed work, and fixed commitments stay put.")
                .font(.subheadline).foregroundStyle(FlowTheme.secondary)
        }
    }
    private var noChanges: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "leaf.circle").font(.largeTitle).foregroundStyle(FlowTheme.ink)
            Text(proposal.issues.isEmpty ? "No reshuffling needed." : "Let's keep it realistic.")
                .font(.headline).foregroundStyle(FlowTheme.ink)
            Text(proposal.issues.isEmpty ? "Capture a thought or keep following your plan. There's nothing new to move right now." : "Some work needs more room than today has. It stays visible, and you can defer it below.")
                .font(.subheadline).foregroundStyle(FlowTheme.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).flowCard(FlowTheme.sage)
    }
    private func changeCard(_ change: ProposalChange) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Button { toggle(change.taskId) } label: {
                    Image(systemName: selected.contains(change.taskId) ? "checkmark.circle.fill" : "circle")
                        .font(.title2).frame(width: 40, height: 44)
                }.accessibilityLabel("\(selected.contains(change.taskId) ? "Exclude" : "Include") \(change.title)")
                Text(change.title).font(.headline).foregroundStyle(FlowTheme.ink)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 8) {
                Label(placement(change.from), systemImage: "minus.circle")
                    .foregroundStyle(FlowTheme.secondary)
                Label(placement(change.to), systemImage: "arrow.turn.down.right")
                    .foregroundStyle(FlowTheme.ink)
            }.font(.subheadline)
            Text(change.explanation).font(.caption).foregroundStyle(FlowTheme.secondary)
            Button(expanded == change.id ? "Done adjusting" : "Choose another time") { expanded = expanded == change.id ? nil : change.id }
                .font(.subheadline.weight(.semibold))
            if expanded == change.id { adjustment(change) }
        }.flowCard().opacity(selected.contains(change.taskId) ? 1 : 0.6)
    }
    private func adjustment(_ change: ProposalChange) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Suggested start", selection: Binding(
                get: { change.to?.start ?? store.time.roundedUp(Date()) },
                set: { setStart($0, for: change) }), displayedComponents: [.date, .hourAndMinute])
            if change.to == nil {
                Button("Place at the time shown") { setStart(store.time.roundedUp(Date()), for: change) }
            } else {
                Button("Keep in queue") {
                    if let index = changes.firstIndex(where: { $0.id == change.id }) {
                        changes[index].to = nil; changes[index].explanation = "You chose to keep this task unscheduled."
                        if change.from == nil { selected.remove(change.id) }
                    }
                }
            }
            Text("We check for overlaps before applying. Your existing commitments are never overwritten.")
                .font(.caption).foregroundStyle(FlowTheme.secondary)
        }
    }
    private var issues: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("A little room needed", systemImage: "info.circle").font(.headline).foregroundStyle(FlowTheme.amber)
            ForEach(proposal.issues) { issue in
                VStack(alignment: .leading, spacing: 8) {
                    Text(issue.message).font(.subheadline).foregroundStyle(FlowTheme.secondary)
                    if let id = issue.taskId, let task = store.task(id), store.block(id)?.locked != true {
                        Button("Defer \(task.title) to tomorrow") {
                            if store.deferTask(task) { dismiss() }
                        }.font(.caption.weight(.semibold))
                    }
                }
            }
        }.flowCard(FlowTheme.peach)
    }
    private var approvalBar: some View {
        Group {
            if changes.isEmpty { SaveAction(title: "Back to Today") { dismiss() } }
            else {
                SaveAction(title: selected.count == changes.count ? "Accept all changes" : "Accept \(selected.count) changes",
                    enabled: !selected.isEmpty) {
                        let accepted = changes.filter { selected.contains($0.taskId) }
                        if store.applyProposal(proposal, acceptedChanges: accepted) { dismiss() }
                    }
            }
        }.padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 8).background(.ultraThinMaterial)
    }
    private func toggle(_ id: UUID) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }
    private func placement(_ block: BlockValue?) -> String {
        guard let block else { return "In your queue · no time assigned" }
        return "\(store.time.label(block.start)), \(store.time.clock(block.start)) – \(store.time.clock(block.end))"
    }
    private func setStart(_ date: Date, for change: ProposalChange) {
        guard let index = changes.firstIndex(where: { $0.id == change.id }), let task = store.task(change.taskId) else { return }
        let end = store.time.calendar.date(byAdding: .minute, value: task.durationMin, to: date) ?? date
        changes[index].to = BlockValue(taskId: task.id, start: date, end: end, locked: false)
        changes[index].explanation = "You chose this time. Checked against other work and fixed commitments before applying."
        selected.insert(change.id)
    }
}
