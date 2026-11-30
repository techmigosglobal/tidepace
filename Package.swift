// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "TidepacePlannerChecks", products: [], targets: [
    .target(name: "PlannerCore", path: "I m here to help name you",
        exclude: ["Assets.xcassets", "Base.lproj", "Info.plist", "PrivacyInfo.xcprivacy", "Views", "FlowDayApp.swift",
            "Models/PlannerModels.swift", "Services/ConstraintStore.swift", "Services/HistoryUndo.swift",
            "Services/TaskRepository.swift", "Services/ReminderManager.swift", "Services/PlannerBackup.swift"],
        sources: ["Models/PlannerValues.swift", "Services/DayTime.swift", "Services/CaptureParser.swift", "Services/SchedulingEngine.swift"]),
    .testTarget(name: "PlannerCoreTests", dependencies: ["PlannerCore"], path: "Tests")
])
