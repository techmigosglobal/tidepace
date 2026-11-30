import SwiftUI

struct PlannerRootView: View {
    let store: TaskRepository
    @State private var selection = 0
    @Bindable private var reminders = ReminderManager.shared
    var body: some View {
        TabView(selection: $selection) {
            TodayView(store: store).tabItem { Label("Today", systemImage: "sun.horizon") }.tag(0)
            TaskLibraryView(store: store).tabItem { Label("Inbox", systemImage: "tray") }.tag(1)
            UpcomingView(store: store).tabItem { Label("Upcoming", systemImage: "calendar") }.tag(2)
            SettingsView(store: store).tabItem { Label("Settings", systemImage: "slider.horizontal.3") }.tag(3)
        }
        .onChange(of: reminders.openedTaskID, initial: true) { _, id in if id != nil { selection = 0 } }
        .task { reminders.sync(tasks: store.tasks.map(\.value), blocks: store.blocks.map(\.value)) }
    }
}
