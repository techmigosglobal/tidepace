import Foundation
import SwiftData

@MainActor struct ConstraintStore {
    let context: ModelContext
    func fetch() throws -> [TimeConstraint] {
        try context.fetch(FetchDescriptor<TimeConstraint>()).sorted { $0.start < $1.start }
    }
    func save(existing: TimeConstraint?, title: String, start: Date, end: Date) {
        if let existing { existing.title = title; existing.start = start; existing.end = end }
        else { context.insert(TimeConstraint(title: title, start: start, end: end)) }
    }
}

extension TaskRepository {
    func saveCommitment(existing: TimeConstraint?, title: String, start: Date, end: Date) -> Bool {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 2000,
              end > start, end.timeIntervalSince(start) <= 31 * 86400 else {
            message = "Choose a title under 2,000 characters and an end after the start, within 31 days."; return false
        }
        let interval = DateInterval(start: start, end: end)
        let blocked = blocks.contains { DayTime.overlaps(interval, DateInterval(start: $0.start, end: $0.end)) }
        if blocked { message = "A task is already in this time. Move it first, then add your commitment."; return false }
        let overlaps = constraints.contains { $0.id != existing?.id && DayTime.overlaps(interval, DateInterval(start: $0.start, end: $0.end)) }
        if overlaps { message = "This overlaps another fixed commitment. Choose a different time."; return false }
        return perform { constraintStore.save(existing: existing, title: title, start: start, end: end) }
    }
    func deleteCommitment(_ item: TimeConstraint) -> Bool { perform { context.delete(item) } }

    func exampleDay() {
        guard tasks.isEmpty && constraints.isEmpty else {
            message = "The example is only added to an empty planner, so your own work stays untouched."; return
        }
        _ = perform {
            let day = Date()
            let morning = time.at(600, on: day) ?? day
            let meetingEnd = time.calendar.date(byAdding: .minute, value: 30, to: morning) ?? morning
            context.insert(TimeConstraint(title: "Team check-in", start: morning, end: meetingEnd))
            let pickup = time.at(945, on: day) ?? day
            let pickupEnd = time.calendar.date(byAdding: .minute, value: 30, to: pickup) ?? pickup
            context.insert(TimeConstraint(title: "School pickup", start: pickup, end: pickupEnd))
            context.insert(PlannerTask(title: "Finish the project outline", duration: 45, dueAt: time.endOfDay(day), importance: true, energy: "High"))
            context.insert(PlannerTask(title: "Book the dentist", duration: 15, dueAt: time.endOfDay(day)))
            context.insert(PlannerTask(title: "Read a chapter", duration: 30, energy: "Low"))
            context.insert(PlannerTask(title: "Plan next week's meals", duration: 25))
        }
    }
}
