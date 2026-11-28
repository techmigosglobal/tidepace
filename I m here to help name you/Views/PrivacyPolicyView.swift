import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Label("Private by design", systemImage: "hand.raised.fill").font(.title.bold()).foregroundStyle(FlowTheme.ink)
                Text("Pacevyn privacy policy · Version 1.0").font(.subheadline).foregroundStyle(FlowTheme.secondary)
                policy("What stays on your iPhone", "Pacevyn stores task titles, durations, deadlines, priorities, energy preferences, completion status, fixed commitments, scheduled times and undo history in local app storage. Planning hours, reminder choices and quiet hours are also stored locally. There is no planning account or automatic sync service.")
                policy("No collection or tracking", "This version sends no planner data to the developer or a server. It includes no advertising, analytics, tracking SDKs or third-party AI. Capture interpretation and scheduling happen on your device. Apple may handle App Store transactions, crash diagnostics or device backups under Apple's own policies and your device settings.")
                policy("Optional notifications", "Pacevyn asks for notification permission only when you enable reminders. Reminders are scheduled locally; no push server or remote notification token is used. Notifications contain generic text and an internal task identifier, never task titles or commitment details. All planning works when permission is denied. Turn reminders off inside the app or in iPhone Settings.")
                policy("Other permissions", "This version does not access your calendars, contacts, photos, location, microphone or health data. Import and export use Apple's file picker; you choose the file or destination. Pacevyn does not browse your other files.")
                policy("Backups you choose", "Exported JSON backups include task details, commitments, placements and day settings. They are not password-encrypted. Only export to a destination you trust. A storage or sharing provider you choose may process that file under its own policy. Imported backups are validated; existing records are not overwritten. App data may also be included in your iPhone's backup according to your Apple settings.")
                policy("Retention and deletion", "Planner data stays in the app until you delete it. Use Settings → Delete all planner data to remove tasks, commitments, undo history and reset planning preferences, and cancel local reminders. Deleting a task removes it from the planner. Old undo payloads may retain that title until the next schedule change or deletion of all planner data. Previously exported files and Apple backups must be managed separately. Uninstalling the app normally removes its local data; restoring a device backup may restore app data.")
                policy("Your choices", "You can edit or delete tasks and commitments, export your planner, merge a supported backup, and change reminder settings without payment or login. No personal data is sold or used for advertising. Protect your device with a passcode; this app is not a password-encrypted vault.")
                policy("Questions and changes", "For help or privacy questions, use the developer's App Support contact on Pacevyn's App Store listing. Do not send private task titles or full backup files unless you choose to. Changes to data handling will be reflected in this policy and the App Store privacy disclosures before the corresponding features are released.")
            }.padding(24)
        }.background(FlowTheme.background).navigationTitle("Privacy policy").navigationBarTitleDisplayMode(.inline)
    }
    private func policy(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundStyle(FlowTheme.ink)
            Text(body).font(.body).foregroundStyle(FlowTheme.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PlannerHelpView: View {
    var body: some View {
        List {
            Section("A calmer first plan") {
                Text("1. Capture a thought. You can include ‘30 minutes’ or ‘tomorrow’ and review the interpretation before saving.")
                Text("2. Add fixed commitments and set your planning hours.")
                Text("3. Tap Replan, review the proposed times, and accept only the changes you want.")
            }
            Section("You're always in control") {
                Text("Replanning never moves locked tasks, completed work or fixed commitments. A deadline is guidance, not permission to overlap something else.")
                Text("Tap a task to edit its title, duration or placement. Tap open space in Today to choose an unscheduled task that fits.")
                Text("If there isn't enough uninterrupted time, the task remains in Inbox. Defer it or choose another day; it has not been lost.")
            }
            Section("Undo and returning tasks") {
                Text("Undo restores the most recent scheduling or deferral change, even after relaunch. It preserves newer edits, completed work and commitments. If a newer commitment prevents a safe undo, nothing moves.")
                Text("Bring to Today returns a future task to Today's queue. It does not pick a time automatically; Replan suggests one for your approval.")
            }
            Section("Your iPhone, your data") {
                Text("No account is needed. Planner data is stored locally, not synced across devices. Export backups regularly if you want a separate copy.")
                Text("Reminders are optional, respect quiet hours, and keep task details off the Lock Screen. Focus or iPhone settings may silence them.")
                Text("Backup imports keep existing records. Conflicting task blocks are left unscheduled; overlapping fixed commitments stop the import.")
            }
        }.scrollContentBackground(.hidden).background(FlowTheme.background)
            .navigationTitle("How planning works").navigationBarTitleDisplayMode(.inline)
    }
}
