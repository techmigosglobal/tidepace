import Foundation

struct TaskValue: Identifiable, Codable, Sendable {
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
    var availabilityFrom: Date? = nil
    var availabilityTo: Date? = nil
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
enum PlannerCodec {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .millisecondsSince1970
        return try encoder.encode(value)
    }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(type, from: data)
    }
}
