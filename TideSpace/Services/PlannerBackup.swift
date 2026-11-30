import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct BackupCommitment: Codable, Sendable {
    let id: UUID
    let title: String
    let start: Date
    let end: Date
}
struct BackupPreferences: Codable, Sendable {
    let startMinute: Int
    let endMinute: Int
    let defaultDuration: Int
}
struct PlannerBackup: Codable, Sendable {
    let format: String
    let exportedAt: Date
    let tasks: [TaskValue]
    let blocks: [BlockValue]
    let commitments: [BackupCommitment]
    let preferences: BackupPreferences
    func validate() throws {
        guard ["tidepace-planner-v1", "pacevyn-planner-v1"].contains(format), tasks.count <= 20000, blocks.count <= tasks.count,
              commitments.count <= 20000, Set(tasks.map(\.id)).count == tasks.count,
              Set(blocks.map(\.taskId)).count == blocks.count,
              Set(commitments.map(\.id)).count == commitments.count,
              (0...1439).contains(preferences.startMinute), (1...1439).contains(preferences.endMinute),
              preferences.endMinute > preferences.startMinute,
              (5...240).contains(preferences.defaultDuration) else { throw invalid }
        for task in tasks {
            guard !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  task.title.count <= 2000, (5...480).contains(task.duration),
                  ["High", "Any", "Low"].contains(task.energy), task.createdAt.timeIntervalSince1970.isFinite,
                  task.availableOn.timeIntervalSince1970.isFinite,
                  task.dueAt?.timeIntervalSince1970.isFinite != false else { throw invalid }
        }
        for block in blocks {
            guard let task = tasks.first(where: { $0.id == block.taskId }),
                  block.end > block.start, abs(block.end.timeIntervalSince(block.start) - Double(task.duration * 60)) < 1 else { throw invalid }
        }
        for item in commitments {
            guard !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  item.title.count <= 2000, item.end > item.start,
                  item.end.timeIntervalSince(item.start) <= 31 * 86400 else { throw invalid }
        }
    }
    private var invalid: PlannerFailure { PlannerFailure(message: "This isn't a supported Tidepace backup. Your current plan has not changed.") }
    func encoded() throws -> Data {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
    static func read(_ url: URL) throws -> PlannerBackup {
        let accessible = url.startAccessingSecurityScopedResource()
        defer { if accessible { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: 5_000_001) ?? Data()
        guard data.count <= 5_000_000 else { throw PlannerFailure(message: "Choose a backup smaller than 5 MB. Nothing was changed.") }
        let backup = try PlannerCodec.decode(PlannerBackup.self, from: data)
        try backup.validate()
        return backup
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension TaskRepository {
    func backup() throws -> BackupDocument {
        let value = PlannerBackup(format: "tidepace-planner-v1", exportedAt: Date(), tasks: tasks.map(\.value),
            blocks: blocks.map(\.value), commitments: constraints.map { BackupCommitment(id: $0.id, title: $0.title, start: $0.start, end: $0.end) },
            preferences: BackupPreferences(startMinute: preferences.startMinute, endMinute: preferences.endMinute, defaultDuration: preferences.defaultDuration))
        try value.validate()
        let data = try value.encoded()
        guard data.count <= 5_000_000 else {
            throw PlannerFailure(message: "This planner exceeds the 5 MB backup limit. Export is stopped so you don't save a file that cannot be imported. Your local data is unchanged.")
        }
        return BackupDocument(data: data)
    }
    func restore(_ backup: PlannerBackup) -> Bool {
        var queued = 0
        var added = 0
        let empty = tasks.isEmpty && constraints.isEmpty
        let success = perform {
            try backup.validate()
            let existingIDs = Set(tasks.map(\.id))
            let newTasks = backup.tasks.filter { !existingIDs.contains($0.id) }
            var occupied = blocks.map { DateInterval(start: $0.start, end: $0.end) }
                + constraints.map { DateInterval(start: $0.start, end: $0.end) }
            for item in backup.commitments where !constraints.contains(where: { $0.id == item.id }) {
                let interval = DateInterval(start: item.start, end: item.end)
                guard !occupied.contains(where: { DayTime.overlaps(interval, $0) }) else {
                    throw PlannerFailure(message: "A backup commitment overlaps your existing plan. No data was imported. Adjust that time first.")
                }
                let model = TimeConstraint(title: item.title, start: item.start, end: item.end)
                model.id = item.id; context.insert(model); occupied.append(interval)
            }
            for value in newTasks {
                let model = PlannerTask(title: value.title, duration: value.duration, dueAt: value.dueAt,
                    importance: value.important, energy: value.energy, availableOn: value.availableOn)
                model.id = value.id; model.createdAt = value.createdAt; model.completed = value.completed
                context.insert(model); added += 1
                if let block = backup.blocks.first(where: { $0.taskId == value.id }) {
                    let interval = DateInterval(start: block.start, end: block.end)
                    if occupied.contains(where: { DayTime.overlaps(interval, $0) }) { queued += 1 }
                    else {
                        context.insert(TaskBlock(taskId: block.taskId, start: block.start, end: block.end, locked: block.locked))
                        occupied.append(interval)
                    }
                }
            }
            if empty {
                preferences.startMinute = backup.preferences.startMinute
                preferences.endMinute = backup.preferences.endMinute
                preferences.defaultDuration = backup.preferences.defaultDuration
            }
        }
        if success { message = "Imported \(added) new tasks. Existing records were kept. \(queued) conflicting placements were left unscheduled." }
        return success
    }
    func deleteAllPlannerData() -> Bool {
        let success = perform {
            for task in tasks { context.delete(task) }
            for block in blocks { context.delete(block) }
            for item in constraints { context.delete(item) }
            for snapshot in snapshots { context.delete(snapshot) }
            for proposal in try context.fetch(FetchDescriptor<ReplanProposal>()) { context.delete(proposal) }
            preferences.startMinute = 540; preferences.endMinute = 1020; preferences.defaultDuration = 30
            preferences.timeZoneID = TimeZone.current.identifier
        }
        if success {
            ReminderManager.shared.enabled = false
            ReminderManager.shared.clearAll()
        }
        return success
    }
}
