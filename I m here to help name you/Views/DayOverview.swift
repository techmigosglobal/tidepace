import SwiftUI

struct DayOverview: View {
    let store: TaskRepository
    @Environment(\.dynamicTypeSize) private var typeSize
    private var total: Int { store.todayTasks.count }
    private var done: Int { store.todayTasks.filter(\.completed).count }
    private var focus: Int { store.todayBlocks.filter { store.task($0.taskId)?.completed == false }.reduce(0) { $0 + Int($1.end.timeIntervalSince($1.start) / 60) } }
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 18) { headline; Spacer(minLength: 0); progressRing }
                VStack(alignment: .leading, spacing: 16) { headline; progressRing }
            }
            HStack(alignment: .top, spacing: 0) {
                metric(value: minutes(focus), title: "Planned focus")
                Spacer()
                metric(value: minutes(store.freeMinutes), title: "Breathing room")
                Spacer()
                metric(value: "\(done)/\(total)", title: "Small wins")
            }
            capacityBar
            HStack(spacing: 6) {
                Image(systemName: "leaf").accessibilityHidden(true)
                Text(total == 0 ? "You don't have to fill every moment." : "A plan is a guide, not a promise.")
            }.font(.caption).foregroundStyle(FlowTheme.ink)
        }.flowCard(FlowTheme.sage)
    }
    private var headline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AT YOUR PACE").font(.caption2.weight(.bold)).tracking(2).foregroundStyle(FlowTheme.ink)
            Text(total == 0 ? "A little structure.\nMore room for life." : "Your day, with\nroom to breathe.")
                .font(.title2.weight(.semibold)).foregroundStyle(FlowTheme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var progressRing: some View {
        ZStack {
            Circle().stroke(FlowTheme.ink.opacity(0.12), lineWidth: 6)
            Circle().trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                .stroke(FlowTheme.ink, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: total == 0 ? "sun.max" : "leaf")
                .font(.title).foregroundStyle(FlowTheme.ink)
        }.frame(width: 66, height: 66)
            .accessibilityElement(children: .ignore).accessibilityLabel("\(done) of \(total) tasks complete")
    }
    private var capacityBar: some View {
        GeometryReader { proxy in
            let hours = store.time.bounds(on: Date(), start: store.preferences.startMinute, end: store.preferences.endMinute)
            let length = max(hours?.duration ?? 1, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(FlowTheme.ink.opacity(0.08))
                if let hours {
                    ForEach(store.todayConstraints) { item in
                        segment(start: item.start, end: item.end, hours: hours, length: length, width: proxy.size.width, color: FlowTheme.amber.opacity(0.6))
                    }
                    ForEach(store.todayBlocks) { item in
                        segment(start: item.start, end: item.end, hours: hours, length: length, width: proxy.size.width, color: FlowTheme.ink.opacity(0.7))
                    }
                }
            }.clipShape(Capsule())
        }.frame(height: 7).accessibilityHidden(true)
    }
    private func segment(start: Date, end: Date, hours: DateInterval, length: Double, width: CGFloat, color: Color) -> some View {
        let offset = min(max(start.timeIntervalSince(hours.start) / length, 0), 1)
        let size = max(0, min(end, hours.end).timeIntervalSince(max(start, hours.start)) / length)
        return Capsule().fill(color).frame(width: width * size).offset(x: width * offset)
    }
    private func metric(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value).font(.headline).foregroundStyle(FlowTheme.ink)
            Text(title).font(.caption2).foregroundStyle(FlowTheme.secondary)
        }.accessibilityElement(children: .combine)
    }
    private func minutes(_ value: Int) -> String {
        value >= 60 ? "\(value / 60)h\(value % 60 == 0 ? "" : " \(value % 60)m")" : "\(value)m"
    }
}
