import Foundation
import SwiftData

@Model final class PlannerTask {
    @Attribute(.unique) var id: UUID
    var title: String
    var durationMin: Int
    var dueAt: Date?
    var importance: Bool
    var energy: String
    var completed: Bool
    var availableOn: Date
    var createdAt: Date

    init(title: String, duration: Int = 30, dueAt: Date? = nil,
         importance: Bool = false, energy: String = "Any", availableOn: Date = .distantPast) {
        id = UUID(); self.title = title; durationMin = duration
        self.dueAt = dueAt; self.importance = importance; self.energy = energy
        completed = false; self.availableOn = availableOn; createdAt = Date()
    }
    var value: TaskValue {
        TaskValue(id: id, title: title, duration: durationMin, dueAt: dueAt,
                  important: importance, energy: energy, completed: completed,
                  availableOn: availableOn, createdAt: createdAt)
    }
}

@Model final class TaskBlock {
    @Attribute(.unique) var id: UUID
    var taskId: UUID
    var start: Date
    var end: Date
    var locked: Bool
    init(taskId: UUID, start: Date, end: Date, locked: Bool = false) {
        id = UUID(); self.taskId = taskId; self.start = start; self.end = end; self.locked = locked
    }
    var value: BlockValue { BlockValue(taskId: taskId, start: start, end: end, locked: locked) }
}

@Model final class TimeConstraint {
    @Attribute(.unique) var id: UUID
    var title: String
    var start: Date
    var end: Date
    var source: String
    var hard: Bool
    init(title: String, start: Date, end: Date) {
        id = UUID(); self.title = title; self.start = start; self.end = end
        source = "Local"; hard = true
    }
    var value: ConstraintValue { ConstraintValue(id: id, title: title, start: start, end: end) }
}

@Model final class UserPreferences {
    @Attribute(.unique) var id: String
    var startMinute: Int
    var endMinute: Int
    var defaultDuration: Int
    var timeZoneID: String
    var revision: Int
    init() {
        id = "local"; startMinute = 540; endMinute = 1020
        defaultDuration = 30; timeZoneID = TimeZone.current.identifier; revision = 0
    }
}

@Model final class ReplanProposal {
    @Attribute(.unique) var id: UUID
    var inputVersion: Int
    var createdAt: Date
    var payload: Data
    var applied: Bool
    init(_ proposal: ScheduleProposal, payload: Data) {
        id = proposal.id; inputVersion = proposal.inputVersion
        createdAt = proposal.createdAt; self.payload = payload; applied = false
    }
}

@Model final class ScheduleSnapshot {
    @Attribute(.unique) var id: UUID
    var version: Int
    var createdAt: Date
    var payload: Data
    init(version: Int, payload: Data) {
        id = UUID(); self.version = version; self.payload = payload; createdAt = Date()
    }
}

// Versioned schema keeps future migrations explicit; storage failures never reset data.
enum PlannerSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [PlannerTask.self, TaskBlock.self, TimeConstraint.self, UserPreferences.self,
         ReplanProposal.self, ScheduleSnapshot.self]
    }
}
enum PlannerMigrations: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [PlannerSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
