import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let store: TaskRepository
    @State private var hours = false
    @State private var exporting = false
    @State private var importing = false
    @State private var document: BackupDocument?
    @State private var imported: PlannerBackup?
    @State private var confirmImport = false
    @State private var confirmDelete = false
    @State private var feedback: String?
    var body: some View {
        NavigationStack {
            Form {
                intro
                Section("Make it yours") {
                    Button { hours = true } label: { Label("Planning hours & defaults", systemImage: "clock") }
                    NavigationLink { ReminderSettingsView(store: store) } label: { Label("Gentle reminders", systemImage: "bell") }
                }
                Section("Your data") {
                    Button(action: export) { Label("Export a backup", systemImage: "square.and.arrow.up") }
                    Button { importing = true } label: { Label("Import a backup", systemImage: "square.and.arrow.down") }
                    Text("Backups contain your task titles, commitments, times and day settings. They are not password-encrypted. Save them somewhere you trust.")
                        .font(.caption).foregroundStyle(FlowTheme.secondary)
                    Button("Delete all planner data", role: .destructive) { confirmDelete = true }
                }
                Section("About Tidepace") {
                    NavigationLink { PrivacyPolicyView() } label: { Label("Privacy policy", systemImage: "hand.raised") }
                    NavigationLink { PlannerHelpView() } label: { Label("How planning works", systemImage: "questionmark.circle") }
                    LabeledContent("Version") {
                        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
                        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
                        Text("\(short) (\(build))")
                    }
                }
            }
            .scrollContentBackground(.hidden).background(FlowTheme.background).navigationTitle("Settings")
            .sheet(isPresented: $hours) { DaySettingsSheet(store: store) }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Tidepace-backup") { result in
                if case .failure = result { feedback = "Export didn't finish. Your local planner has not changed." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in prepareImport(result) }
            .confirmationDialog("Import this backup?", isPresented: $confirmImport, titleVisibility: .visible) {
                Button("Import and keep existing data") { if let imported { _ = store.restore(imported) }; imported = nil }
                Button("Cancel", role: .cancel) { imported = nil }
            } message: { Text("\(imported?.tasks.count ?? 0) tasks in this file. Existing records are never overwritten. Conflicting task placements stay unscheduled; overlapping commitments stop the import.") }
            .confirmationDialog("Delete all planner data?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    if store.deleteAllPlannerData() { feedback = "Planner data and local reminders were deleted. Exported files and device backups are not affected." }
                }
            } message: { Text("Tasks, commitments, undo history and day settings will be removed from this app. This cannot be undone. Export a backup first if you want to keep them.") }
            .alert("Your planner", isPresented: Binding(get: { feedback != nil }, set: { if !$0 { feedback = nil } })) {
                Button("OK", role: .cancel) { feedback = nil }
            } message: { Text(feedback ?? "") }
            .plannerAlerts(store)
        }
    }
    private var intro: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Label("Your day. Your pace.", systemImage: "leaf").font(.title2.weight(.semibold)).foregroundStyle(FlowTheme.ink)
                Text("No account, ads or tracking. Your plan lives on this iPhone.").font(.subheadline).foregroundStyle(FlowTheme.secondary)
            }.padding(.vertical, 8)
        }
    }
    private func export() {
        do { document = try store.backup(); exporting = true }
        catch { feedback = (error as? PlannerFailure)?.message ?? "Couldn't prepare your backup. Your local data is safe." }
    }
    private func prepareImport(_ result: Result<URL, Error>) {
        do { imported = try PlannerBackup.read(result.get()); confirmImport = true }
        catch { feedback = (error as? PlannerFailure)?.message ?? "Couldn't read this backup. Choose a Tidepace JSON backup. Your current plan is unchanged." }
    }
}

struct ReminderSettingsView: View {
    let store: TaskRepository
    @Bindable private var reminders = ReminderManager.shared
    @Environment(\.openURL) private var openURL
    var body: some View {
        Form {
            Section {
                Text("A nudge, not another demand.").font(.title2.weight(.semibold)).foregroundStyle(FlowTheme.ink)
                Text("Reminders arrive at scheduled task start times. Task titles never appear in notifications. You choose whether to allow them.")
                    .font(.subheadline).foregroundStyle(FlowTheme.secondary)
                Toggle("Remind me at task starts", isOn: Binding(get: { reminders.enabled }, set: { value in
                    if value { Task { await reminders.enable(); sync() } }
                    else { reminders.enabled = false; reminders.clearAll() }
                })).accessibilityIdentifier("reminderToggle")
                Text(permissionText).font(.caption).foregroundStyle(FlowTheme.secondary)
                if reminders.status == .denied {
                    Button("Open notification settings") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    }
                }
            }
            Section("Quiet hours") {
                DatePicker("Quiet from", selection: timeBinding(start: true), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: timeBinding(start: false), displayedComponents: .hourAndMinute)
                Text("Tasks that begin during quiet hours do not send reminders. Matching times disable quiet hours. Snooze waits 10 minutes, unless that falls in quiet hours.")
                    .font(.caption).foregroundStyle(FlowTheme.secondary)
            }
            Section {
                LabeledContent("Scheduled reminders", value: "\(reminders.scheduledCount)")
                Button("Send a test reminder") { Task { await reminders.testReminder() } }
                Text("Up to 60 upcoming task starts are scheduled. Reopening Tidepace refreshes them. Focus and system settings can silence or delay delivery; reminders are not alarms.")
                    .font(.caption).foregroundStyle(FlowTheme.secondary)
            }
        }
        .scrollContentBackground(.hidden).background(FlowTheme.background).navigationTitle("Gentle reminders")
        .task { await reminders.refresh(); sync() }
        .alert("Reminders", isPresented: Binding(get: { reminders.feedback != nil }, set: { if !$0 { reminders.feedback = nil } })) {
            Button("OK", role: .cancel) { reminders.feedback = nil }
        } message: { Text(reminders.feedback ?? "") }
    }
    private var permissionText: String {
        switch reminders.status {
        case .authorized, .provisional, .ephemeral: "iPhone permission allowed. You can switch reminders off here anytime."
        case .denied: "iPhone permission denied. Capture, editing and planning still work normally."
        case .notDetermined: "Permission is requested only when you turn reminders on."
        @unknown default: "Check notification permission in iPhone Settings."
        }
    }
    private func timeBinding(start: Bool) -> Binding<Date> {
        Binding(get: { store.time.at(start ? reminders.quietStart : reminders.quietEnd, on: Date()) ?? Date() }, set: { date in
            let c = Calendar.current
            let minute = c.component(.hour, from: date) * 60 + c.component(.minute, from: date)
            if start { reminders.quietStart = minute } else { reminders.quietEnd = minute }
            sync()
        })
    }
    private func sync() { reminders.sync(tasks: store.tasks.map(\.value), blocks: store.blocks.map(\.value)) }
}
