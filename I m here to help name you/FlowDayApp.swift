import SwiftUI
import SwiftData

@MainActor @Observable final class AppSession {
    var repository: TaskRepository?
    var failed = false
    private var container: ModelContainer?
    init() { open() }
    func open() {
        do {
            let schema = Schema(versionedSchema: PlannerSchemaV1.self)
            let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            let container = try ModelContainer(for: schema, migrationPlan: PlannerMigrations.self,
                                               configurations: [configuration])
            self.container = container
            repository = try TaskRepository(container: container)
            failed = false
        } catch {
            NSLog("Pacevyn local storage could not be opened.")
            failed = true
        }
    }
}

@main struct FlowDayApp: App {
    @UIApplicationDelegateAdaptor(ReminderDelegate.self) private var reminderDelegate
    @State private var session = AppSession()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Group {
                if let store = session.repository { PlannerRootView(store: store) }
                else {
                    VStack(spacing: 20) {
                        ContentUnavailableView("Your plan is safe", systemImage: "externaldrive.badge.exclamationmark",
                            description: Text("Pacevyn couldn't open local storage. No saved data has been replaced."))
                        Button("Try again") { session.open() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .tint(FlowTheme.ink)
            .onChange(of: phase) { _, newValue in
                if newValue == .active {
                    session.repository?.updateTimeZone()
                    if let store = session.repository {
                        ReminderManager.shared.sync(tasks: store.tasks.map(\.value), blocks: store.blocks.map(\.value))
                    }
                }
            }
        }
    }
}
