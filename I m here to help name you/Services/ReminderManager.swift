import Foundation
import Observation
import UserNotifications
import UIKit

@MainActor @Observable final class ReminderManager {
    static let shared = ReminderManager()
    private let defaults = UserDefaults.standard
    private let center = UNUserNotificationCenter.current()
    private var syncing: Task<Void, Never>?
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
    func sync(tasks: [TaskValue], blocks: [BlockValue]) {
        let previous = syncing
        previous?.cancel()
        let taskIDs = Set(tasks.filter { !$0.completed }.map(\.id))
        let candidates = blocks.filter { taskIDs.contains($0.taskId) && $0.start > Date() }
        syncing = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await refresh()
            guard !Task.isCancelled else { return }
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let obsolete = pending.filter { request in
                if request.identifier.hasPrefix("pacevyn-start-") { return true }
                if request.identifier.hasPrefix("pacevyn-snooze-") {
                    let id = (request.content.userInfo["taskID"] as? String).flatMap(UUID.init(uuidString:))
                    return !enabled || id.map { !taskIDs.contains($0) } == true
                }
                return !enabled && request.identifier.hasPrefix("pacevyn-")
            }
            center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier))
            let delivered = await center.deliveredNotifications()
            guard !Task.isCancelled else { return }
            center.removeDeliveredNotifications(withIdentifiers: delivered.filter { notification in
                let id = (notification.request.content.userInfo["taskID"] as? String).flatMap(UUID.init(uuidString:))
                return id.map { !taskIDs.contains($0) } == true
            }.map { $0.request.identifier })
            scheduledCount = 0
            guard enabled && allowed else { return }
            for block in candidates.sorted(by: { $0.start < $1.start }).prefix(60) {
                guard !Task.isCancelled else { return }
                if isQuiet(block.start) { continue }
                do {
                    try await schedule(id: "pacevyn-start-\(block.taskId)", taskID: block.taskId, at: block.start)
                    if Task.isCancelled {
                        center.removePendingNotificationRequests(withIdentifiers: ["pacevyn-start-\(block.taskId)"])
                        return
                    }
                    scheduledCount += 1
                } catch { feedback = "Some reminders couldn't be scheduled. Reopen the app to try again." }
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
    private func content(taskID: UUID?) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = "A little room for your next step"
        content.body = "Open Pacevyn to see your plan. Your task details stay private."
        content.sound = .default
        content.threadIdentifier = "pacevyn-plan"
        content.categoryIdentifier = "PACEVYN_TASK"
        if let taskID { content.userInfo = ["taskID": taskID.uuidString] }
        return content
    }
    func schedule(id: String, taskID: UUID?, at date: Date) async throws {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try await center.add(UNNotificationRequest(identifier: id, content: content(taskID: taskID), trigger: trigger))
    }
    func testReminder() async {
        await refresh()
        guard enabled && allowed else { feedback = "Enable reminders first. Your planner works either way."; return }
        do {
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            try await center.add(UNNotificationRequest(identifier: "pacevyn-test", content: content(taskID: nil), trigger: trigger))
            feedback = "A private test reminder is scheduled in 5 seconds. Test reminders ignore quiet hours; normal reminders do not."
        } catch { feedback = "The test reminder couldn't be scheduled." }
    }
    func snooze(taskID: UUID?) async {
        let date = Date().addingTimeInterval(600)
        guard enabled, !isQuiet(date) else { return }
        try? await schedule(id: "pacevyn-snooze-\(taskID?.uuidString ?? "test")", taskID: taskID, at: date)
    }
    func clearAll() {
        syncing?.cancel()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        scheduledCount = 0
    }
}

final class ReminderDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let snooze = UNNotificationAction(identifier: "SNOOZE", title: "Snooze 10 minutes", options: [])
        center.setNotificationCategories([UNNotificationCategory(identifier: "PACEVYN_TASK",
            actions: [snooze], intentIdentifiers: [])])
        return true
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse) async {
        let id = (response.notification.request.content.userInfo["taskID"] as? String).flatMap(UUID.init(uuidString:))
        let action = response.actionIdentifier
        if action == "SNOOZE" { await ReminderManager.shared.snooze(taskID: id) }
        else if action == UNNotificationDefaultActionIdentifier {
            await MainActor.run { ReminderManager.shared.openedTaskID = id }
        }
    }
}
