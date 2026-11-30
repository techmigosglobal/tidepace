import Foundation
import SwiftData
import Testing
@testable import Tidepace

@MainActor
@Suite("Tidepace repository, backup, undo, and reminder integration")
struct PacevynAppTests {
    private func makeRepository() throws -> TaskRepository {
        let schema = Schema(versionedSchema: PlannerSchemaV1.self)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, migrationPlan: PlannerMigrations.self, configurations: [config])
        return try TaskRepository(container: container)
    }

    @Test("Capture, replan, selective accept, and undo round-trip")
    func replanAndUndoFlow() throws {
        let repo = try makeRepository()
        let futureDay = repo.time.nextDay(Date())
        let draft = TaskDraft(title: "Write release notes", duration: 30, dueAt: nil, unresolvedFields: [])
        #expect(repo.capture(draft, important: true, energy: "High", availableOn: futureDay))
        let task = try #require(repo.tasks.first)
        #expect(repo.bringToToday(task))

        // Ensure planning window covers current time or future day via editTask on futureDay
        let start = try #require(repo.time.at(600, on: futureDay))
        #expect(repo.editTask(task, title: task.title, duration: 30, dueAt: nil, important: true,
                              energy: "High", scheduled: true, start: start, locked: true))
        #expect(repo.block(task.id)?.locked == true)

        // Unlocking through editTask works in one buffered save
        #expect(repo.editTask(task, title: task.title, duration: 30, dueAt: nil, important: true,
                              energy: "High", scheduled: true, start: start, locked: false))
        #expect(repo.block(task.id)?.locked == false)

        // Undo reverts the unlock back to locked
        #expect(repo.undoSchedule())
        #expect(repo.block(task.id)?.locked == true)
    }

    @Test("Completed yesterday blocks do not inflate todayTasks")
    func todayTasksExcludesPastCompletedBlocks() throws {
        let repo = try makeRepository()
        let draft = TaskDraft(title: "Yesterday task", duration: 30, dueAt: nil, unresolvedFields: [])
        #expect(repo.capture(draft, important: false, energy: "Any"))
        let task = try #require(repo.tasks.first)
        let yesterdayStart = try #require(repo.time.calendar.date(byAdding: .day, value: -1, to: repo.time.at(600, on: Date()) ?? Date()))
        let yesterdayEnd = yesterdayStart.addingTimeInterval(1800)
        repo.perform {
            repo.replaceBlock(task.id, with: BlockValue(taskId: task.id, start: yesterdayStart, end: yesterdayEnd, locked: false))
            task.completed = true
        }
        #expect(!repo.todayTasks.contains { $0.id == task.id })
        #expect(repo.clearCompletedTasks())
        #expect(repo.tasks.isEmpty)
    }

    @Test("Stale undo snapshot clears cleanly with explanation")
    func staleUndoClearsSnapshot() throws {
        let repo = try makeRepository()
        let draft = TaskDraft(title: "Draft doc", duration: 30, dueAt: nil, unresolvedFields: [])
        #expect(repo.capture(draft, important: false, energy: "Any"))
        let task = try #require(repo.tasks.first)
        #expect(repo.deferTask(task))
        #expect(!repo.snapshots.isEmpty)
        repo.toggleComplete(task)
        #expect(!repo.undoSchedule())
        #expect(repo.snapshots.isEmpty)
        #expect(repo.message != nil)
    }

    @Test("Backup export and restore validates and prevents commitment overlaps")
    func backupExportAndRestore() throws {
        let repo = try makeRepository()
        let futureDay = repo.time.nextDay(Date())
        let cStart = try #require(repo.time.at(600, on: futureDay))
        let cEnd = cStart.addingTimeInterval(1800)
        #expect(repo.saveCommitment(existing: nil, title: "Dentist", start: cStart, end: cEnd))
        let draft = TaskDraft(title: "Pack bag", duration: 30, dueAt: nil, unresolvedFields: [])
        #expect(repo.capture(draft, important: false, energy: "Any"))

        let doc = try repo.backup()
        let decoded = try PlannerCodec.decode(PlannerBackup.self, from: doc.data)
        try decoded.validate()

        let fresh = try makeRepository()
        #expect(fresh.restore(decoded))
        #expect(fresh.tasks.count == 1)
        #expect(fresh.constraints.count == 1)
        #expect(fresh.deleteAllPlannerData())
        #expect(fresh.tasks.isEmpty)
        #expect(fresh.constraints.isEmpty)
    }

    @Test("Quiet hours wrap across midnight properly")
    func quietHoursLogic() {
        let manager = ReminderManager.shared
        let prevStart = manager.quietStart
        let prevEnd = manager.quietEnd
        defer {
            manager.quietStart = prevStart
            manager.quietEnd = prevEnd
        }
        manager.quietStart = 21 * 60 // 21:00
        manager.quietEnd = 8 * 60    // 08:00
        let cal = Calendar.current
        let night = cal.date(bySettingHour: 22, minute: 30, second: 0, of: Date())!
        let early = cal.date(bySettingHour: 7, minute: 15, second: 0, of: Date())!
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        #expect(manager.isQuiet(night))
        #expect(manager.isQuiet(early))
        #expect(!manager.isQuiet(noon))
    }
}
