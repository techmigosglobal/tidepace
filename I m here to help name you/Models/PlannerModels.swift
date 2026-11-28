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

struct TaskValue: Identifiable, Sendable {
    let id: UUID
    let title: String
    let duration: Int
    let dueAt: Date?
    let important: Bool
    let energy: String
    let completed: Bool
    let availableOn: Date
    let createdAt: Date
}

struct BlockValue: Codable, Equatable, Sendable {
    let taskId: UUID
    var start: Date
    var end: Date
    var locked: Bool
}

struct ConstraintValue: Identifiable, Sendable {
    let id: UUID
    let title: String
    let start: Date
    let end: Date
}

struct ProposalChange: Identifiable, Codable, Equatable, Sendable {
    var id: UUID { taskId }
    let taskId: UUID
    let title: String
    let from: BlockValue?
    var to: BlockValue?
    var explanation: String
}

struct PlanIssue: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let taskId: UUID?
    let message: String
    init(taskId: UUID? = nil, message: String) {
        id = UUID(); self.taskId = taskId; self.message = message
    }
}

struct ScheduleProposal: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let inputVersion: Int
    let createdAt: Date
    let date: Date
    let timeZoneID: String
    var changes: [ProposalChange]
    var issues: [PlanIssue]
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

enum PlannerCodec {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return try encoder.encode(value)
    }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(type, from: data)
    }
}
