import Foundation
import SwiftData
import Observation

struct PlannerFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor @Observable final class TaskRepository {
    let context: ModelContext
    let constraintStore: ConstraintStore
    private(set) var tasks: [PlannerTask] = []
    private(set) var blocks: [TaskBlock] = []
    private(set) var constraints: [TimeConstraint] = []
    private(set) var snapshots: [ScheduleSnapshot] = []
    let preferences: UserPreferences
    var message: String?
    var storageError: String?
    var time: DayTime { DayTime(timeZoneID: preferences.timeZoneID) }

    init(container: ModelContainer) throws {
        context = ModelContext(container)
        context.autosaveEnabled = false
        constraintStore = ConstraintStore(context: context)
        let found = try context.fetch(FetchDescriptor<UserPreferences>())
        if let saved = found.first { preferences = saved }
        else {
            let prefs = UserPreferences(); preferences = prefs
            context.insert(prefs); try context.save()
        }
        try reload()
        ReminderManager.shared.sync(tasks: tasks.map(\.value), blocks: blocks.map(\.value))
    }

    func reload() throws {
        let savedTasks = try context.fetch(FetchDescriptor<PlannerTask>()).sorted { $0.createdAt < $1.createdAt }
        let savedBlocks = try context.fetch(FetchDescriptor<TaskBlock>()).sorted { $0.start < $1.start }
        let savedConstraints = try constraintStore.fetch()
        let savedSnapshots = try context.fetch(FetchDescriptor<ScheduleSnapshot>())
        tasks = savedTasks
        blocks = savedBlocks
        constraints = savedConstraints
        snapshots = savedSnapshots
        storageError = nil
    }
    func task(_ id: UUID) -> PlannerTask? { tasks.first { $0.id == id } }
    func block(_ id: UUID) -> TaskBlock? { blocks.first { $0.taskId == id } }
    var todayTasks: [PlannerTask] {
        let day = time.day(Date())
        return tasks.filter { task in
            if let existing = block(task.id) {
                if task.completed { return DayTime.overlaps(DateInterval(start: existing.start, end: existing.end), day) }
                return existing.start < day.end
            }
            return task.availableOn < day.end
        }
    }
    var queue: [PlannerTask] {
        tasks.filter { !$0.completed && (block($0.id) == nil || (block($0.id)?.start ?? .distantPast) >= time.day(Date()).end) }
            .sorted { SchedulingEngine.precedes($0.value, $1.value) }
    }
    var priorities: [PlannerTask] {
        Array(todayTasks.filter { !$0.completed }.sorted { SchedulingEngine.precedes($0.value, $1.value) }.prefix(3))
    }
    var todayBlocks: [TaskBlock] {
        let day = time.day(Date())
        return blocks.filter { DayTime.overlaps(DateInterval(start: $0.start, end: $0.end), day) }
    }
    var todayConstraints: [TimeConstraint] {
        let day = time.day(Date())
        return constraints.filter { DayTime.overlaps(DateInterval(start: $0.start, end: $0.end), day) }
    }
    var freeMinutes: Int {
        guard let hours = time.bounds(on: Date(), start: preferences.startMinute, end: preferences.endMinute) else { return 0 }
        let occupied = todayBlocks.map { DateInterval(start: $0.start, end: $0.end) }
            + todayConstraints.map { DateInterval(start: $0.start, end: $0.end) }
        let gaps = SchedulingEngine.freeIntervals(in: hours, occupied: occupied, after: Date())
        return Int(gaps.reduce(0) { $0 + $1.duration } / 60)
    }

    @discardableResult func perform(_ work: () throws -> Void) -> Bool {
        guard storageError == nil else {
            message = "Please reopen Tidepace before making more changes. Your saved data has not been replaced."
            return false
        }
        do {
            try work(); preferences.revision += 1
            try context.save()
        } catch {
            context.rollback()
            do { try reload() } catch { storageError = "Tidepace couldn't read your saved plan. Your data has not been replaced." }
            message = (error as? PlannerFailure)?.message ?? "Couldn't save this change. Your previous plan is safe. Please try again."
            return false
        }
        do {
            try reload()
            ReminderManager.shared.sync(tasks: tasks.map(\.value), blocks: blocks.map(\.value))
        } catch {
            ReminderManager.shared.clearAll()
            storageError = "Your change was saved, but Tidepace couldn't refresh your plan. Reopen the app before making more changes."
            message = storageError
        }
        return true
    }

    func capture(_ draft: TaskDraft, important: Bool, energy: String, availableOn: Date = .distantPast) -> Bool {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              draft.title.count <= 2000, (5...480).contains(draft.duration),
              ["High", "Any", "Low"].contains(energy) else {
            message = "Choose a title under 2,000 characters and a duration between 5 minutes and 8 hours."; return false
        }
        return perform {
            context.insert(PlannerTask(title: draft.title, duration: draft.duration, dueAt: draft.dueAt,
                                       importance: important, energy: energy, availableOn: availableOn))
        }
    }

    func editTask(_ task: PlannerTask, title: String, duration: Int, dueAt: Date?, important: Bool,
                  energy: String, scheduled: Bool, start: Date, locked: Bool) -> Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 2000,
              (5...480).contains(duration), ["High", "Any", "Low"].contains(energy) else {
            message = "Choose a title under 2,000 characters and a duration between 5 minutes and 8 hours."; return false
        }
        let existing = block(task.id)?.value
        let end = time.calendar.date(byAdding: .minute, value: duration, to: start) ?? start
        let updated = scheduled ? BlockValue(taskId: task.id, start: start, end: end, locked: locked) : nil
        let timeChanged = existing?.start != updated?.start || existing?.end != updated?.end
        if existing?.locked == true && updated?.locked != false && existing != updated {
            message = "Unlock this task on Today before moving or resizing it."; return false
        }
        if let updated, !task.completed, timeChanged {
            let hours = time.bounds(on: start, start: preferences.startMinute, end: preferences.endMinute)
            if let error = SchedulingEngine.placementError(updated, others: blocks.map(\.value),
                constraints: constraints.map(\.value), hours: hours, now: Date()) {
                message = error; return false
            }
        }
        if task.completed && existing != updated {
            message = "Mark this task unfinished before changing its placement."; return false
        }
        return perform {
            if existing != updated {
                try HistoryUndo.record([ProposalChange(taskId: task.id, title: title, from: existing,
                    to: updated, explanation: "Manual placement", availabilityFrom: task.availableOn,
                    availabilityTo: updated.map { time.calendar.startOfDay(for: $0.start) } ?? task.availableOn)],
                    in: context, version: preferences.revision + 1)
                replaceBlock(task.id, with: updated)
            }
            task.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            task.durationMin = duration; task.dueAt = dueAt; task.importance = important; task.energy = energy
            if updated != nil { task.availableOn = time.calendar.startOfDay(for: start) }
        }
    }

    func toggleComplete(_ task: PlannerTask) { _ = perform { task.completed.toggle() } }
    func toggleLock(_ task: PlannerTask) {
        guard let block = block(task.id) else { return }
        _ = perform { block.locked.toggle() }
    }
    func deferTask(_ task: PlannerTask) -> Bool {
        guard !task.completed else { message = "Mark this task unfinished before deferring it."; return false }
        if block(task.id)?.locked == true { message = "Unlock this task before deferring it."; return false }
        return perform {
            let base = max(Date(), max(task.availableOn, block(task.id)?.start ?? .distantPast))
            let next = time.nextDay(base)
            try HistoryUndo.record([ProposalChange(taskId: task.id, title: task.title,
                from: block(task.id)?.value, to: nil, explanation: "Deferred to another day",
                availabilityFrom: task.availableOn, availabilityTo: next)],
                in: context, version: preferences.revision + 1)
            task.availableOn = next
            replaceBlock(task.id, with: nil)
        }
    }
    @discardableResult func bringToToday(_ task: PlannerTask) -> Bool {
        guard !task.completed else { message = "Mark this task unfinished first."; return false }
        if block(task.id)?.locked == true { message = "Unlock this task before bringing it to Today."; return false }
        return perform {
            let today = time.calendar.startOfDay(for: Date())
            try HistoryUndo.record([ProposalChange(taskId: task.id, title: task.title,
                from: block(task.id)?.value, to: nil, explanation: "Returned to Today's queue",
                availabilityFrom: task.availableOn, availabilityTo: today)],
                in: context, version: preferences.revision + 1)
            replaceBlock(task.id, with: nil)
            task.availableOn = today
        }
    }
    func deleteTask(_ task: PlannerTask) -> Bool {
        perform {
            replaceBlock(task.id, with: nil)
            for snapshot in snapshots { context.delete(snapshot) }
            for proposal in try context.fetch(FetchDescriptor<ReplanProposal>()) { context.delete(proposal) }
            context.delete(task)
        }
    }
    func clearCompletedTasks() -> Bool {
        let completed = tasks.filter(\.completed)
        guard !completed.isEmpty else { return true }
        return perform {
            for task in completed {
                replaceBlock(task.id, with: nil)
                context.delete(task)
            }
            for snapshot in snapshots { context.delete(snapshot) }
            for proposal in try context.fetch(FetchDescriptor<ReplanProposal>()) { context.delete(proposal) }
        }
    }
    func replaceBlock(_ taskId: UUID, with value: BlockValue?) {
        for old in blocks where old.taskId == taskId { context.delete(old) }
        if let value { context.insert(TaskBlock(taskId: taskId, start: value.start, end: value.end, locked: value.locked)) }
    }

    func proposePlan() -> ScheduleProposal? {
        guard storageError == nil else {
            message = "Please reopen Tidepace before replanning. Your saved data has not been replaced."
            return nil
        }
        updateTimeZone()
        let proposal = SchedulingEngine.proposePlan(date: Date(), tasks: tasks.map(\.value), blocks: blocks.map(\.value),
            constraints: constraints.map(\.value), startMinute: preferences.startMinute,
            endMinute: preferences.endMinute, constraintsVersion: preferences.revision, time: time)
        do {
            let payload = try PlannerCodec.encode(proposal)
            for old in try context.fetch(FetchDescriptor<ReplanProposal>()) { context.delete(old) }
            context.insert(ReplanProposal(proposal, payload: payload))
            try context.save(); return proposal
        } catch {
            context.rollback(); message = "Couldn't save this proposal. Nothing in your plan has changed."; return nil
        }
    }

    func applyProposal(_ proposal: ScheduleProposal, acceptedChanges: [ProposalChange]) -> Bool {
        let meaningful = acceptedChanges.filter { $0.from != $0.to }
        return perform {
            guard proposal.inputVersion == preferences.revision,
                  proposal.timeZoneID == TimeZone.current.identifier else {
                throw PlannerFailure(message: "Your day changed while this review was open. Cancel and tap Replan for a fresh suggestion.")
            }
            guard let saved = try context.fetch(FetchDescriptor<ReplanProposal>()).first(where: { $0.id == proposal.id }),
                  !saved.applied else { throw PlannerFailure(message: "This proposal is no longer available. Tap Replan again.") }
            let original = try PlannerCodec.decode(ScheduleProposal.self, from: saved.payload)
            guard !meaningful.isEmpty else { throw PlannerFailure(message: "Choose at least one new placement, or cancel to keep your plan.") }
            let selectedIDs = Set(meaningful.map(\.taskId))
            guard selectedIDs.count == meaningful.count else { throw PlannerFailure(message: "Each task can only have one placement.") }
            let retained = blocks.map(\.value).filter { !selectedIDs.contains($0.taskId) }
            let combined = retained + meaningful.compactMap(\.to)
            for change in meaningful {
                guard let item = task(change.taskId), !item.completed,
                      let expected = original.changes.first(where: { $0.taskId == change.taskId }),
                      expected.from == change.from, block(change.taskId)?.value == change.from,
                      change.from?.locked != true else {
                    throw PlannerFailure(message: "A task changed. Cancel and request a fresh plan.")
                }
                if let to = change.to {
                    guard to.taskId == change.taskId else { throw PlannerFailure(message: "That placement belongs to a different task.") }
                    let hours = time.bounds(on: to.start, start: preferences.startMinute, end: preferences.endMinute)
                    if let error = SchedulingEngine.placementError(to, others: combined,
                        constraints: constraints.map(\.value), hours: hours, now: Date()) {
                        throw PlannerFailure(message: "\(item.title): \(error)")
                    }
                }
            }
            let deltas = meaningful.map { change -> ProposalChange in
                var result = change
                result.availabilityFrom = task(change.taskId)?.availableOn
                result.availabilityTo = change.to.map { time.calendar.startOfDay(for: $0.start) } ?? result.availabilityFrom
                return result
            }
            try HistoryUndo.record(deltas, in: context, version: preferences.revision + 1)
            for change in deltas {
                replaceBlock(change.taskId, with: change.to)
                if let available = change.availabilityTo { task(change.taskId)?.availableOn = available }
            }
            saved.applied = true
        }
    }

    func undoSchedule() -> Bool {
        var staleReason: String?
        let ok = perform {
            guard let snapshot = snapshots.max(by: { $0.createdAt < $1.createdAt }) else {
                throw PlannerFailure(message: "There's no schedule change to undo yet.")
            }
            let deltas = try PlannerCodec.decode([ProposalChange].self, from: snapshot.payload)
            let safe = deltas.filter { change in
                guard let item = task(change.taskId), !item.completed,
                      block(change.taskId)?.value == change.to,
                      change.availabilityTo == nil || item.availableOn == change.availabilityTo else { return false }
                if let from = change.from {
                    let duration = Int(from.end.timeIntervalSince(from.start) / 60)
                    return duration == item.durationMin && (change.availabilityFrom ?? item.availableOn) <= from.start
                }
                return true
            }
            if safe.isEmpty {
                context.delete(snapshot)
                staleReason = "Recent edits changed those tasks, so the last schedule change could not be restored."
                return
            }
            let ids = Set(safe.map(\.taskId))
            let others = blocks.map(\.value).filter { !ids.contains($0.taskId) } + safe.compactMap(\.from)
            for change in safe {
                if let restored = change.from {
                    let interval = DateInterval(start: restored.start, end: restored.end)
                    guard let hours = time.bounds(on: restored.start, start: preferences.startMinute, end: preferences.endMinute),
                          restored.start >= hours.start, restored.end <= hours.end else {
                        throw PlannerFailure(message: "Undo no longer fits your planning hours. Restore those hours or choose a new time; nothing was changed.")
                    }
                    let occupied = others.filter { $0.taskId != restored.taskId }.map { DateInterval(start: $0.start, end: $0.end) }
                        + constraints.map { DateInterval(start: $0.start, end: $0.end) }
                    if occupied.contains(where: { DayTime.overlaps(interval, $0) }) {
                        throw PlannerFailure(message: "Undo would overlap a newer commitment or task. Move that item first; nothing was changed.")
                    }
                }
            }
            for change in safe {
                replaceBlock(change.taskId, with: change.from)
                if let available = change.availabilityFrom { task(change.taskId)?.availableOn = available }
            }
            context.delete(snapshot)
        }
        if let staleReason { message = staleReason; return false }
        return ok
    }

    func updatePreferences(start: Int, end: Int, duration: Int) -> Bool {
        guard (0...1439).contains(start), (1...1439).contains(end), end > start,
              (5...240).contains(duration) else {
            message = "Choose valid daytime planning hours and a default duration between 5 and 240 minutes."; return false
        }
        return perform {
            preferences.startMinute = start; preferences.endMinute = end; preferences.defaultDuration = duration
        }
    }
    func updateTimeZone() {
        guard preferences.timeZoneID != TimeZone.current.identifier else { return }
        if perform({ preferences.timeZoneID = TimeZone.current.identifier }) {
            message = "Your time zone changed. Existing blocks keep their actual times; review Today and Replan if needed."
        }
    }
}
