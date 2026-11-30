import Foundation
import Observation
import UserNotifications
import UIKit

@MainActor @Observable final class ReminderManager {
    static let shared = ReminderManager()
    private let defaults = UserDefaults.standard
    private let center = UNUserNotificationCenter.current()
    private var pendingOperation: Task<Void, Never>?
    private var scheduleRevision = 0
    private var cleanupRevision = 0
    private var liveBlocks: [UUID: BlockValue] = [:]
    private var hasSyncedBlocks = false
    var enabled: Bool { didSet { defaults.set(enabled, forKey: "reminders.enabled") } }
    var quietStart: Int { didSet { defaults.set(quietStart, forKey: "reminders.quietStart") } }
    var quietEnd: Int { didSet { defaults.set(quietEnd, forKey: "reminders.quietEnd") } }
    private(set) var status: UNAuthorizationStatus = .notDetermined
    private(set) var scheduledCount = 0
    var feedback: String?
    var openedTaskID: UUID?

    private init() {
        enabled = defaults.bool(forKey: "reminders.enabled")
        quietStart = defaults.object(forKey: "reminders.quietStart") as? Int ?? 1260
        quietEnd = defaults.object(forKey: "reminders.quietEnd") as? Int ?? 480
    }
    var allowed: Bool { status == .authorized || status == .provisional || status == .ephemeral }
    func refresh() async { status = await center.notificationSettings().authorizationStatus }
    func enable() async {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            enabled = granted
            await refresh()
            if !granted { feedback = "Reminders are off. Planning still works normally. You can allow notifications in iPhone Settings." }
        } catch { enabled = false; feedback = "Couldn't request permission. Your planner still works without reminders." }
    }

    // All additions and cleanup share one queue, including background snooze actions.
    @discardableResult private func enqueue(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let previous = pendingOperation
        let operation = Task { @MainActor in
            await previous?.value
            guard !Task.isCancelled else { return }
            await work()
        }
        pendingOperation = operation
        return operation
    }

    func sync(tasks: [TaskValue], blocks: [BlockValue]) {
        scheduleRevision += 1
        let revision = scheduleRevision
        let taskIDs = Set(tasks.filter { !$0.completed }.map(\.id))
        liveBlocks = [:]
        for block in blocks where taskIDs.contains(block.taskId) { liveBlocks[block.taskId] = block }
        hasSyncedBlocks = true
        let candidates = blocks.filter { taskIDs.contains($0.taskId) && $0.start > Date() }
        enqueue {
            guard revision == self.scheduleRevision else { return }
            await self.refresh()
            guard revision == self.scheduleRevision else { return }
            let pending = await self.center.pendingNotificationRequests()
            guard revision == self.scheduleRevision else { return }
            let obsolete = pending.filter { request in
                if request.identifier.hasPrefix("tidepace-start-") || request.identifier.hasPrefix("pacevyn-start-") { return true }
                guard request.identifier.hasPrefix("tidepace-") || request.identifier.hasPrefix("pacevyn-") else { return false }
                if !self.enabled || !self.allowed { return true }
                if request.identifier.hasPrefix("tidepace-snooze-") || request.identifier.hasPrefix("pacevyn-snooze-") {
                    guard self.matchesPlacement(request.content.userInfo) else { return true }
                    if let trigger = request.trigger as? UNCalendarNotificationTrigger,
                       let date = trigger.nextTriggerDate() { return self.isQuiet(date) }
                }
                return false
            }
            self.center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier))
            let delivered = await self.center.deliveredNotifications()
            guard revision == self.scheduleRevision else { return }
            let outdated = delivered.filter { notification in
                let request = notification.request
                guard request.identifier.hasPrefix("tidepace-") || request.identifier.hasPrefix("pacevyn-") else { return false }
                return !self.enabled || !self.allowed || !self.matchesPlacement(request.content.userInfo)
            }
            self.center.removeDeliveredNotifications(withIdentifiers: outdated.map { $0.request.identifier })
            self.scheduledCount = 0
            guard self.enabled && self.allowed else { return }
            let obsoleteIDs = Set(obsolete.map(\.identifier))
            let retainedSnoozes = pending.filter {
                ($0.identifier.hasPrefix("tidepace-snooze-") || $0.identifier.hasPrefix("pacevyn-snooze-"))
                    && !obsoleteIDs.contains($0.identifier)
            }.count
            for block in candidates
                .filter({ !self.isQuiet($0.start) })
                .sorted(by: { $0.start < $1.start })
                .prefix(max(0, 60 - retainedSnoozes)) {
                guard revision == self.scheduleRevision else { return }
                let id = "tidepace-start-\(block.taskId)"
                do {
                    try await self.schedule(id: id, taskID: block.taskId, placement: block, at: block.start)
                    guard revision == self.scheduleRevision else {
                        self.center.removePendingNotificationRequests(withIdentifiers: [id])
                        return
                    }
                    self.scheduledCount += 1
                } catch { self.feedback = "Some reminders couldn't be scheduled. Reopen the app to try again." }
            }
        }
    }
    func isQuiet(_ date: Date) -> Bool {
        let cal = Calendar.current
        let minute = cal.component(.hour, from: date) * 60 + cal.component(.minute, from: date)
        if quietStart == quietEnd { return false }
        if quietStart < quietEnd { return minute >= quietStart && minute < quietEnd }
        return minute >= quietStart || minute < quietEnd
    }
    private func matchesPlacement(_ info: [AnyHashable: Any]) -> Bool {
        guard let rawID = info["taskID"] as? String else { return true }
        guard let id = UUID(uuidString: rawID), let block = liveBlocks[id],
              let start = info["placementStart"] as? Double,
              let end = info["placementEnd"] as? Double else { return false }
        return block.start.timeIntervalSince1970 == start && block.end.timeIntervalSince1970 == end
    }
    private func content(taskID: UUID?, placement: BlockValue? = nil) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "A little room for your next step"
        content.body = "Open Tidepace to see your plan. Your task details stay private."
        content.sound = .default
        content.threadIdentifier = "tidepace-plan"
        content.categoryIdentifier = "TIDEPACE_TASK"
        if let taskID { content.userInfo["taskID"] = taskID.uuidString }
        if let placement {
            content.userInfo["placementStart"] = placement.start.timeIntervalSince1970
            content.userInfo["placementEnd"] = placement.end.timeIntervalSince1970
        }
        return content
    }
    private func schedule(id: String, taskID: UUID?, placement: BlockValue?, at date: Date) async throws {
        var parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        parts.timeZone = Calendar.current.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content(taskID: taskID, placement: placement), trigger: trigger)
        try await center.add(request)
    }
    func testReminder() async {
        let cleanup = cleanupRevision
        let operation = enqueue {
            await self.refresh()
            guard cleanup == self.cleanupRevision, self.enabled && self.allowed else {
                if cleanup == self.cleanupRevision { self.feedback = "Enable reminders first. Your planner works either way." }
                return
            }
            do {
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
                try await self.center.add(UNNotificationRequest(identifier: "tidepace-test", content: self.content(taskID: nil), trigger: trigger))
                guard cleanup == self.cleanupRevision, self.enabled else {
                    self.center.removePendingNotificationRequests(withIdentifiers: ["tidepace-test"])
                    return
                }
                self.feedback = "A private test reminder is scheduled in 5 seconds. Test reminders ignore quiet hours; normal reminders do not."
            } catch { self.feedback = "The test reminder couldn't be scheduled." }
        }
        await operation.value
    }
    func snooze(taskID: UUID?, scheduledStart: Date?, scheduledEnd: Date?) async {
        let cleanup = cleanupRevision
        let date = Date().addingTimeInterval(600)
        let operation = enqueue {
            await self.refresh()
            guard cleanup == self.cleanupRevision, self.enabled && self.allowed, !self.isQuiet(date) else { return }
            let placement: BlockValue?
            if let taskID {
                if self.hasSyncedBlocks {
                    guard let live = self.liveBlocks[taskID],
                          live.start == scheduledStart, live.end == scheduledEnd else { return }
                    placement = live
                } else if let scheduledStart, let scheduledEnd {
                    // Cold-launch background snooze before repository sync: schedule now; sync() validates once loaded.
                    placement = BlockValue(taskId: taskID, start: scheduledStart, end: scheduledEnd, locked: false)
                } else {
                    return
                }
            } else {
                placement = nil
            }
            let id = "tidepace-snooze-\(taskID?.uuidString ?? "test")"
            do {
                try await self.schedule(id: id, taskID: taskID, placement: placement, at: date)
                let latest = taskID.flatMap { self.liveBlocks[$0] }
                let unchanged = taskID == nil || !self.hasSyncedBlocks
                    || (latest?.start == scheduledStart && latest?.end == scheduledEnd)
                if cleanup != self.cleanupRevision || !self.enabled || !unchanged || self.isQuiet(date) {
                    self.center.removePendingNotificationRequests(withIdentifiers: [id])
                }
            } catch { self.feedback = "The snoozed reminder couldn't be scheduled. Your plan is unchanged." }
        }
        await operation.value
    }
    func clearAll() {
        scheduleRevision += 1
        cleanupRevision += 1
        liveBlocks = [:]
        pendingOperation?.cancel()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        scheduledCount = 0
        enqueue {
            self.center.removeAllPendingNotificationRequests()
            self.center.removeAllDeliveredNotifications()
        }
    }
}

final class ReminderDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let snooze = UNNotificationAction(identifier: "SNOOZE", title: "Snooze 10 minutes", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: "TIDEPACE_TASK",
            actions: [snooze], intentIdentifiers: [])])
        return true
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let id = (info["taskID"] as? String).flatMap(UUID.init(uuidString:))
        let start = (info["placementStart"] as? Double).map { Date(timeIntervalSince1970: $0) }
        let end = (info["placementEnd"] as? Double).map { Date(timeIntervalSince1970: $0) }
        let action = response.actionIdentifier
        if action == "SNOOZE" { await ReminderManager.shared.snooze(taskID: id, scheduledStart: start, scheduledEnd: end) }
        else if action == UNNotificationDefaultActionIdentifier {
            await MainActor.run { ReminderManager.shared.openedTaskID = id }
        }
    }
}
