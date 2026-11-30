import Foundation
import Testing
@testable import PlannerCore

@Suite("Tidepace capture and deterministic scheduling")
struct PlannerCoreTests {
    let time = DayTime(timeZoneID: "America/New_York")
    func date(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    func task(duration: Int = 30, completed: Bool = false, available: Date = .distantPast,
              due: Date? = nil, important: Bool = false, energy: String = "Any") -> TaskValue {
        TaskValue(id: UUID(), title: "Prepare a thoughtful plan", duration: duration, dueAt: due,
            important: important, energy: energy, completed: completed, availableOn: available,
            createdAt: date("2026-01-01T10:00:00Z"))
    }
    @Test("Capture keeps a reviewable deadline distinct from scheduling")
    func capture() {
        let now = date("2026-06-01T14:00:00Z")
        let draft = CaptureParser.capture("Write proposal tomorrow 45 minutes", defaultDuration: 30, now: now, time: time)
        #expect(draft.title == "Write proposal")
        #expect(draft.duration == 45)
        #expect(draft.dueAt == time.endOfDay(time.nextDay(now)))
    }
    @Test("Ambiguous expressions retain words and warnings")
    func ambiguous() {
        let draft = CaptureParser.capture("Review today or tomorrow 10 min 20 min at 4pm", defaultDuration: 30, time: time)
        #expect(draft.dueAt == nil)
        #expect(draft.duration == 30)
        #expect(draft.title.contains("tomorrow"))
        #expect(draft.unresolvedFields.count >= 2)
    }
    @Test("Title-only capture is saveable", arguments: ["Buy bread", "tomorrow", "30 minutes"])
    func titleOnly(_ text: String) {
        #expect(!CaptureParser.capture(text, defaultDuration: 30, time: time).title.isEmpty)
    }
    @Test("Protected work and commitments stay untouched")
    func protected() throws {
        let now = date("2026-06-01T12:00:00Z")
        let locked = task(), done = task(completed: true), new = task(duration: 60)
        let blocks = [BlockValue(taskId: locked.id, start: time.at(540, on: now)!, end: time.at(570, on: now)!, locked: true),
            BlockValue(taskId: done.id, start: time.at(570, on: now)!, end: time.at(600, on: now)!, locked: false)]
        let constraint = ConstraintValue(id: UUID(), title: "School pickup", start: time.at(600, on: now)!, end: time.at(630, on: now)!)
        let plan = SchedulingEngine.proposePlan(date: now, tasks: [locked, done, new], blocks: blocks,
            constraints: [constraint], startMinute: 540, endMinute: 1020, constraintsVersion: 2, time: time, now: now)
        #expect(plan.changes.count == 1)
        let to = try #require(plan.changes.first?.to)
        #expect(to.taskId == new.id)
        #expect(to.start == time.at(630, on: now))
        #expect(to.start >= now)
    }
    @Test("Busy days leave unfit tasks visible as issues")
    func noRoom() {
        let now = date("2026-06-01T12:00:00Z"), item = task(duration: 90)
        let plan = SchedulingEngine.proposePlan(date: now, tasks: [item], blocks: [], constraints: [],
            startMinute: 540, endMinute: 600, constraintsVersion: 1, time: time, now: now)
        #expect(plan.changes.isEmpty)
        #expect(plan.issues.contains { $0.taskId == item.id })
    }
    @Test("Deferred and future-scheduled tasks are not pulled into Today")
    func future() {
        let now = date("2026-06-01T12:00:00Z")
        let deferred = task(available: time.nextDay(now)), placed = task()
        let start = time.at(600, on: time.nextDay(now))!
        let block = BlockValue(taskId: placed.id, start: start, end: start.addingTimeInterval(1800), locked: false)
        let plan = SchedulingEngine.proposePlan(date: now, tasks: [deferred, placed], blocks: [block], constraints: [],
            startMinute: 540, endMinute: 1020, constraintsVersion: 1, time: time, now: now)
        #expect(plan.changes.isEmpty)
    }
    @Test("Partial acceptance rejects overlap with an unchanged task")
    func partialOverlap() {
        let now = date("2026-06-01T12:00:00Z")
        let start = time.at(600, on: now)!
        let retained = BlockValue(taskId: UUID(), start: start, end: start.addingTimeInterval(1800), locked: false)
        let move = BlockValue(taskId: UUID(), start: start, end: start.addingTimeInterval(900), locked: false)
        let error = SchedulingEngine.placementError(move, others: [retained], constraints: [],
            hours: time.bounds(on: now, start: 540, end: 1020), now: now)
        #expect(error?.contains("overlaps") == true)
    }
    @Test("Manual placement cannot start in the past or outside hours")
    func invalidPlacement() {
        let now = date("2026-06-01T15:00:00Z")
        let block = BlockValue(taskId: UUID(), start: now.addingTimeInterval(-1800), end: now, locked: false)
        #expect(SchedulingEngine.placementError(block, others: [], constraints: [], hours: time.bounds(on: now, start: 540, end: 1020), now: now) != nil)
    }
    @Test("Merged occupied intervals do not invent gaps")
    func merged() {
        let origin = date("2026-06-01T14:00:00Z")
        let occupied = [DateInterval(start: origin.addingTimeInterval(600), duration: 1800), DateInterval(start: origin.addingTimeInterval(900), duration: 2400)]
        let gaps = SchedulingEngine.freeIntervals(in: DateInterval(start: origin, duration: 3600), occupied: occupied, after: origin)
        #expect(gaps.count == 2)
        #expect(gaps.reduce(0) { $0 + $1.duration } == 900)
    }
    @Test("Stable inputs produce stable placements")
    func stable() {
        let now = date("2026-06-01T12:00:00Z"), items = [task(), task(duration: 15), task(important: true)]
        func plan() -> ScheduleProposal {
            SchedulingEngine.proposePlan(date: now, tasks: items, blocks: [], constraints: [],
                startMinute: 540, endMinute: 1020, constraintsVersion: 1, time: time, now: now)
        }
        #expect(plan().changes == plan().changes)
    }
    @Test("Calendar days reflect DST", arguments: [("2026-03-08T12:00:00Z", 23), ("2026-11-01T12:00:00Z", 25)])
    func dst(_ value: (String, Int)) { #expect(Int(time.day(date(value.0)).duration / 3600) == value.1) }
    @Test("Quarter-hour rounding never goes backwards through a repeated hour", arguments: ["2026-11-01T05:01:00Z", "2026-11-01T06:01:00Z", "2026-11-01T06:59:00Z", "2026-03-08T06:59:00Z"])
    func rounding(_ stamp: String) {
        let input = date(stamp), rounded = time.roundedUp(date(stamp))
        #expect(rounded >= input)
        #expect(time.calendar.component(.minute, from: rounded) % 15 == 0)
        #expect(rounded.timeIntervalSince(input) <= 900)
    }
    @Test("Old undo payloads without availability deltas still decode")
    func oldUndo() throws {
        let id = UUID()
        let text = "[{\"taskId\":\"\(id)\",\"title\":\"A task\",\"explanation\":\"Manual placement\"}]"
        let changes = try PlannerCodec.decode([ProposalChange].self, from: Data(text.utf8))
        #expect(changes.first?.taskId == id)
        #expect(changes.first?.availabilityFrom == nil)
    }
    @Test("Preposition 'at' in normal phrases does not trigger a time warning")
    func prepositionAtNoWarning() {
        let draft = CaptureParser.capture("Pick up groceries at the market", defaultDuration: 30, time: time)
        #expect(draft.unresolvedFields.isEmpty)
        let timed = CaptureParser.capture("Meet Sam at 4pm", defaultDuration: 30, time: time)
        #expect(!timed.unresolvedFields.isEmpty)
    }
    @Test("Overdue low-energy task still prefers an afternoon slot when available")
    func lowEnergyOverdueAfternoon() throws {
        let now = date("2026-06-01T12:00:00Z") // 08:00 America/New_York
        let overdue = task(duration: 30, due: date("2026-05-31T23:59:00Z"), energy: "Low")
        let plan = SchedulingEngine.proposePlan(date: now, tasks: [overdue], blocks: [],
            constraints: [], startMinute: 540, endMinute: 1020, constraintsVersion: 1, time: time, now: now)
        let to = try #require(plan.changes.first?.to)
        #expect(time.calendar.component(.hour, from: to.start) >= 13)
    }
}
