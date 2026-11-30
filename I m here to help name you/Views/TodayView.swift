import SwiftUI

private enum TodaySheet: Identifiable {
    case capture, settings, task(PlannerTask), commitment(TimeConstraint?), review(ScheduleProposal), openSpace(start: Date, end: Date)
    var id: String {
        switch self {
        case .capture: "capture"
        case .settings: "settings"
        case .task(let task): "task-\(task.id)"
        case .commitment(let item): "commitment-\(item?.id.uuidString ?? "new")"
        case .review(let proposal): "review-\(proposal.id)"
        case .openSpace(let start, _): "openSpace-\(start.timeIntervalSince1970)"
        }
    }
}

struct TodayView: View {
    @Bindable var store: TaskRepository
    @State private var sheet: TodaySheet?
    @State private var showCompleted = false
    @State private var confirmClearCompleted = false
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        dateHeader
                        DayOverview(store: store)
                        if let error = store.storageError { Text(error).foregroundStyle(.red) }
                        if !store.snapshots.isEmpty { undoBanner }
                        if store.tasks.isEmpty && store.constraints.isEmpty { emptyPrompt }
                        if !store.priorities.isEmpty { priorities }
                        timeline
                        queue
                        if store.tasks.contains(where: \.completed) { completed }
                        privacyFooter
                    }.padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 24)
                }
                .background(FlowTheme.background)
            }
            .toolbar { navigationBar }
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { actionBar }
            .sheet(item: $sheet) { route in destination(route) }
            .onChange(of: ReminderManager.shared.openedTaskID, initial: true) { _, id in
                guard let id else { return }
                if let task = store.task(id) { sheet = .task(task) }
                ReminderManager.shared.openedTaskID = nil
            }
            .confirmationDialog("Clear completed tasks?", isPresented: $confirmClearCompleted, titleVisibility: .visible) {
                Button("Clear completed", role: .destructive) { _ = store.clearCompletedTasks() }
            } message: { Text("Removes finished tasks from your planner. Your active and upcoming work stays untouched.") }
            .alert("Let's adjust that", isPresented: Binding(
                get: { sheet == nil && store.message != nil },
                set: { if !$0 { store.message = nil } })) {
                    Button("OK", role: .cancel) { store.message = nil }
                } message: { Text(store.message ?? "") }
        }
    }

    private var dateHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                Text(Date(), format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.subheadline).foregroundStyle(FlowTheme.secondary)
                Text("Today").font(.largeTitle.bold()).foregroundStyle(FlowTheme.ink)
            }
            Spacer()
            FlowBadge(text: "A fresh start", color: FlowTheme.amber)
        }
    }
    @ToolbarContentBuilder private var navigationBar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: 7) {
                Image(systemName: "sun.horizon.fill").foregroundStyle(FlowTheme.ink)
                Text("Tidepace").font(.headline).foregroundStyle(FlowTheme.ink)
            }.accessibilityElement(children: .combine)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { sheet = .settings } label: { Image(systemName: "slider.horizontal.3") }
                .accessibilityLabel("Day settings").accessibilityIdentifier("daySettings")
        }
    }
    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                if let proposal = store.proposePlan() { sheet = .review(proposal) }
            } label: { Label("Replan", systemImage: "arrow.triangle.2.circlepath")
                    .font(.headline).padding(.vertical, 15).frame(maxWidth: .infinity) }
            .buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityIdentifier("replan")
            Button { sheet = .capture } label: {
                Label("Capture", systemImage: "plus").font(.headline)
                    .padding(.vertical, 15).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).accessibilityIdentifier("capture")
        }
        .padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 8).background(.ultraThinMaterial)
    }
    private var undoBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle").foregroundStyle(FlowTheme.ink)
            Text("Your last change is saved.").font(.subheadline)
            Spacer()
            Button("Undo") { _ = store.undoSchedule() }.font(.subheadline.bold())
        }.padding(14).background(FlowTheme.sage, in: RoundedRectangle(cornerRadius: 18))
    }
    private var emptyPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Start with what's on your mind", systemImage: "leaf")
                .font(.headline).foregroundStyle(FlowTheme.ink)
            Text("One thought is enough. Capture it now; decide where it fits later.")
                .font(.subheadline).foregroundStyle(FlowTheme.secondary)
            Button { store.exampleDay() } label: {
                HStack { Text("Try an example day"); Image(systemName: "arrow.right") }
            }.font(.subheadline.weight(.semibold)).accessibilityIdentifier("exampleDay")
        }.flowCard()
    }
    private var priorities: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Make room for", detail: "YOUR TOP 3")
            ForEach(store.priorities) { task in
                HStack(spacing: 12) {
                    Button { store.toggleComplete(task) } label: {
                        Image(systemName: "circle").font(.title2).frame(width: 44, height: 44)
                    }.accessibilityLabel("Complete \(task.title)")
                    Button { sheet = .task(task) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text("\(task.durationMin) min\(task.importance ? " · Priority" : "")")
                                .font(.caption).foregroundStyle(FlowTheme.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                    TaskActions(store: store, task: task) { sheet = .task(task) }
                }
            }
        }.flowCard()
    }
    private var timeline: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionHeading(title: "Your timeline", detail: planningHours)
                Button { sheet = .commitment(nil) } label: {
                    Image(systemName: "calendar.badge.plus").frame(width: 44, height: 44)
                }.accessibilityLabel("Add fixed commitment").accessibilityIdentifier("addCommitment")
            }
            DayTimeline(store: store, editTask: { sheet = .task($0) },
                        editCommitment: { sheet = .commitment($0) },
                        selectGap: { sheet = .openSpace(start: $0, end: $1) })
        }
    }
    private var planningHours: String {
        guard let hours = store.time.bounds(on: Date(), start: store.preferences.startMinute,
                                            end: store.preferences.endMinute) else { return "Check hours" }
        return "\(store.time.clock(hours.start)) – \(store.time.clock(hours.end))"
    }
    private var queue: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Room for later", detail: "\(store.queue.count) IN QUEUE")
            if store.queue.isEmpty {
                HStack(spacing: 12) {
                    Image(systemName: "tray").font(.title2).foregroundStyle(FlowTheme.secondary)
                    Text("A clear queue. New thoughts can land here.").font(.subheadline).foregroundStyle(FlowTheme.secondary)
                }.flowCard()
            } else {
                ForEach(store.queue) { task in
                    QueueRow(store: store, task: task) { sheet = .task(task) }
                }
            }
        }
    }
    private var completed: some View {
        DisclosureGroup(isExpanded: $showCompleted) {
            ForEach(store.tasks.filter(\.completed)) { task in
                HStack {
                    Button { store.toggleComplete(task) } label: { Image(systemName: "checkmark.circle.fill") }
                        .accessibilityLabel("Mark \(task.title) unfinished")
                    Button(task.title) { sheet = .task(task) }.foregroundStyle(FlowTheme.secondary)
                    Spacer()
                    TaskActions(store: store, task: task) { sheet = .task(task) }
                }.padding(.vertical, 8)
            }
            Button("Clear completed", role: .destructive) { confirmClearCompleted = true }
                .font(.caption.weight(.semibold)).padding(.top, 6)
        } label: {
            Text("\(store.tasks.filter(\.completed).count) small wins").font(.subheadline.weight(.semibold))
        }.flowCard()
    }
    private var privacyFooter: some View {
        NavigationLink { PrivacyPolicyView() } label: {
            HStack(spacing: 6) {
                Image(systemName: "iphone.gen3").accessibilityHidden(true)
                Text("Just you and your day. Privacy policy.")
            }.font(.caption).foregroundStyle(FlowTheme.secondary).frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder private func destination(_ route: TodaySheet) -> some View {
        switch route {
        case .capture: CaptureSheet(store: store)
        case .settings: DaySettingsSheet(store: store)
        case .task(let task): TaskEditorSheet(store: store, task: task)
        case .commitment(let item): CommitmentSheet(store: store, item: item)
        case .review(let proposal): ReplanReviewSheet(store: store, proposal: proposal)
        case .openSpace(let start, let end): OpenSpaceSheet(store: store, start: start, end: end)
        }
    }
}
