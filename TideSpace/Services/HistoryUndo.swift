import Foundation
import SwiftData

@MainActor enum HistoryUndo {
    static func record(_ changes: [ProposalChange], in context: ModelContext, version: Int) throws {
        let payload = try PlannerCodec.encode(changes)
        for snapshot in try context.fetch(FetchDescriptor<ScheduleSnapshot>()) { context.delete(snapshot) }
        context.insert(ScheduleSnapshot(version: version, payload: payload))
    }
}
