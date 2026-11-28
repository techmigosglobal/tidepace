import SwiftUI
import UIKit

enum FlowTheme {
    static let background = adaptive(0xF7F8F3, dark: 0x111C19)
    static let surface = adaptive(0xFFFFFF, dark: 0x1D2A26)
    static let ink = adaptive(0x254F42, dark: 0xB7DEC4)
    static let sage = adaptive(0xE6EDDF, dark: 0x2C4033)
    static let peach = adaptive(0xF6E9DC, dark: 0x45352B)
    static let amber = adaptive(0x8F562D, dark: 0xF0B987)
    static let secondary = adaptive(0x606C64, dark: 0xADBDB2)
    static let line = adaptive(0xDEE5DD, dark: 0x34483C)
    private static func adaptive(_ light: Int, dark: Int) -> Color {
        Color(uiColor: UIColor { trait in
            let hex = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

extension View {
    func flowCard(_ color: Color = FlowTheme.surface) -> some View {
        self.padding(18).background(color, in: RoundedRectangle(cornerRadius: 24))
    }
    func plannerAlerts(_ store: TaskRepository) -> some View {
        modifier(PlannerAlertModifier(store: store))
    }
}

private struct PlannerAlertModifier: ViewModifier {
    @Bindable var store: TaskRepository
    func body(content: Content) -> some View {
        content.alert("Let's adjust that", isPresented: Binding(
            get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
                Button("OK", role: .cancel) { store.message = nil }
            } message: { Text(store.message ?? "") }
    }
}

struct SectionHeading: View {
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(FlowTheme.ink)
            Spacer()
            Text(detail).font(.caption).foregroundStyle(FlowTheme.secondary)
        }.accessibilityAddTraits(.isHeader)
    }
}

struct FlowBadge: View {
    let text: String
    var color: Color = FlowTheme.ink
    var body: some View {
        Text(text).font(.caption.weight(.medium))
            .foregroundStyle(color).padding(.horizontal, 9).padding(.vertical, 5)
            .background(color.opacity(0.08), in: Capsule())
    }
}

struct SaveAction: View {
    let title: String
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 15)
        }
        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).disabled(!enabled)
    }
}
