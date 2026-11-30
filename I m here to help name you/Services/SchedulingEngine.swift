import Foundation

struct SchedulingEngine {
    static func proposePlan(date: Date, tasks: [TaskValue], blocks: [BlockValue],
                            constraints: [ConstraintValue], startMinute: Int, endMinute: Int,
                            constraintsVersion: Int, time: DayTime, now: Date = Date()) -> ScheduleProposal {
        var proposal = ScheduleProposal(id: UUID(), inputVersion: constraintsVersion,
            createdAt: now, date: date, timeZoneID: time.calendar.timeZone.identifier,
            changes: [], issues: [])
        guard let hours = time.bounds(on: date, start: startMinute, end: endMinute) else {
            proposal.issues.append(PlanIssue(message: "These planning hours aren't valid on this day. Check day settings."))
            return proposal
        }
        let day = time.day(date)
        let doneIDs = Set(tasks.filter(\.completed).map(\.id))
        let protected = blocks.filter { $0.locked || doneIDs.contains($0.taskId) }
        var occupied = constraints.map { DateInterval(start: $0.start, end: $0.end) }
        occupied += protected.map { DateInterval(start: $0.start, end: $0.end) }
        proposal.issues += conflicts(in: occupied.filter { DayTime.overlaps($0, day) })
        let protectedIDs = Set(protected.map(\.taskId))
        let candidates = tasks.filter { task in
            !task.completed && task.availableOn < day.end && !protectedIDs.contains(task.id)
            && !blocks.contains { $0.taskId == task.id && $0.start >= day.end }
        }.sorted { precedes($0, $1) }
        for block in protected where block.end < now && !doneIDs.contains(block.taskId)
            && DayTime.overlaps(DateInterval(start: block.start, end: block.end), day) {
            proposal.issues.append(PlanIssue(taskId: block.taskId,
                message: "A locked task is earlier than now. It stays put; unlock it if you'd like to replan it."))
        }
        for task in candidates {
            let from = blocks.first { $0.taskId == task.id }
            let available = freeIntervals(in: hours, occupied: occupied, after: max(now, task.availableOn))
            let slot = selectSlot(task: task, gaps: available, time: time)
            if let slot {
                let to = BlockValue(taskId: task.id, start: slot.start, end: slot.end, locked: false)
                occupied.append(slot)
                if let due = task.dueAt, slot.end > due {
                    proposal.issues.append(PlanIssue(taskId: task.id,
                        message: "\(task.title) can't finish before its due date. This is the earliest realistic slot; you can change the deadline or defer it."))
                }
                if from != to {
                    proposal.changes.append(ProposalChange(taskId: task.id, title: task.title, from: from,
                        to: to, explanation: explanation(task: task, slot: slot, time: time)))
                }
            } else {
                let reason = "No uninterrupted \(task.duration)-minute gap remains. Keep it in your queue or choose another day."
                proposal.issues.append(PlanIssue(taskId: task.id, message: "\(task.title): \(reason)"))
                if from != nil {
                    proposal.changes.append(ProposalChange(taskId: task.id, title: task.title,
                        from: from, to: nil, explanation: reason))
                }
            }
        }
        return proposal
    }

    static func precedes(_ lhs: TaskValue, _ rhs: TaskValue) -> Bool {
        let a = lhs.dueAt ?? .distantFuture, b = rhs.dueAt ?? .distantFuture
        if a != b { return a < b }
        if lhs.important != rhs.important { return lhs.important }
        if lhs.energy != rhs.energy {
            let order = ["High": 0, "Any": 1, "Low": 2]
            return (order[lhs.energy] ?? 1) < (order[rhs.energy] ?? 1)
        }
        if lhs.duration != rhs.duration { return lhs.duration < rhs.duration }
        if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    static func freeIntervals(in bounds: DateInterval, occupied: [DateInterval], after: Date) -> [DateInterval] {
        var cursor = max(bounds.start, after)
        guard cursor < bounds.end else { return [] }
        var gaps: [DateInterval] = []
        for block in occupied.sorted(by: { $0.start < $1.start }) {
            guard block.end > cursor, block.start < bounds.end else { continue }
            if block.start > cursor { gaps.append(DateInterval(start: cursor, end: min(block.start, bounds.end))) }
            cursor = max(cursor, block.end)
            if cursor >= bounds.end { break }
        }
        if cursor < bounds.end { gaps.append(DateInterval(start: cursor, end: bounds.end)) }
        return gaps
    }

    private static func selectSlot(task: TaskValue, gaps: [DateInterval], time: DayTime) -> DateInterval? {
        let slots = gaps.compactMap { gap -> DateInterval? in
            let start = time.roundedUp(gap.start)
            guard let end = time.calendar.date(byAdding: .minute, value: task.duration, to: start),
                  end <= gap.end else { return nil }
            return DateInterval(start: start, end: end)
        }
        let onTime = slots.filter { $0.end <= (task.dueAt ?? .distantFuture) }
        let feasible = onTime.isEmpty ? slots : onTime
        if task.energy == "High", let morning = feasible.first(where: { time.calendar.component(.hour, from: $0.start) < 12 }) {
            return morning
        }
        if task.energy == "Low" {
            var afternoonSlots: [DateInterval] = []
            for gap in gaps {
                let afternoon = time.at(13 * 60, on: gap.start) ?? gap.start
                let start = time.roundedUp(max(gap.start, afternoon))
                if let end = time.calendar.date(byAdding: .minute, value: task.duration, to: start),
                   end <= gap.end, start < end {
                    afternoonSlots.append(DateInterval(start: start, end: end))
                }
            }
            if let onTimeAfternoon = afternoonSlots.first(where: { $0.end <= (task.dueAt ?? .distantFuture) }) {
                return onTimeAfternoon
            }
            if onTime.isEmpty, let lateAfternoon = afternoonSlots.first {
                return lateAfternoon
            }
        }
        return feasible.first
    }

    private static func explanation(task: TaskValue, slot: DateInterval, time: DayTime) -> String {
        var reasons = ["Fits an uninterrupted \(task.duration)-minute gap"]
        if let due = task.dueAt, slot.end <= due { reasons.append("finishes before your due date") }
        else if task.important { reasons.append("your priority gets first available time") }
        else { reasons.append("uses the earliest available time") }
        let hour = time.calendar.component(.hour, from: slot.start)
        if task.energy == "High" && hour < 12 { reasons.append("morning suits your high-energy preference") }
        if task.energy == "Low" && hour >= 13 { reasons.append("afternoon suits your low-energy preference") }
        return reasons.joined(separator: "; ") + ". Locked items and commitments stay unchanged."
    }

    static func conflicts(in intervals: [DateInterval]) -> [PlanIssue] {
        let sorted = intervals.sorted { $0.start < $1.start }
        var furthest: Date?
        for interval in sorted {
            if let furthest, interval.start < furthest {
                return [PlanIssue(message: "Some protected blocks overlap. They stay unchanged; edit them on Today to resolve the conflict.")]
            }
            furthest = max(furthest ?? interval.end, interval.end)
        }
        return []
    }

    static func placementError(_ block: BlockValue, others: [BlockValue],
                               constraints: [ConstraintValue], hours: DateInterval?, now: Date? = nil) -> String? {
        guard block.start < block.end else { return "The end must be after the start." }
        if let now, block.start < now { return "Choose a future start time. Work isn't placed in the past." }
        if let hours {
            if block.start < hours.start || block.end > hours.end { return "This task doesn't fit inside your planning hours." }
        } else { return "Check your planning hours for this date." }
        let interval = DateInterval(start: block.start, end: block.end)
        if others.contains(where: { $0.taskId != block.taskId && DayTime.overlaps(interval, DateInterval(start: $0.start, end: $0.end)) }) {
            return "This overlaps another task. Choose a different time or replan both tasks."
        }
        if let conflict = constraints.first(where: { DayTime.overlaps(interval, DateInterval(start: $0.start, end: $0.end)) }) {
            return "This overlaps \(conflict.title). Your fixed commitment stays protected."
        }
        return nil
    }
}
