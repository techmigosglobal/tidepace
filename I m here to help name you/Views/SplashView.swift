import SwiftUI

struct SplashView: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var appeared = false
    @State private var startDate = Date()

    var body: some View {
        ZStack {
            FlowTheme.background.ignoresSafeArea()
            TimelineView(.animation(paused: reduceMotion || !appeared)) { context in
                let elapsed = appeared ? max(0, context.date.timeIntervalSince(startDate)) : 0
                VStack(spacing: 24) {
                    dancingLogo(at: elapsed)
                        .scaleEffect(appeared ? 1 : 0.82)
                        .opacity(appeared ? 1 : 0)

                    VStack(spacing: 6) {
                        Text("Tidepace")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(FlowTheme.ink)
                        Text("Making room for your day")
                            .font(.caption)
                            .foregroundStyle(FlowTheme.secondary)
                    }
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 8)

                    loadingDots(at: elapsed)
                        .opacity(appeared ? 1 : 0)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Tidepace loading")
        .task {
            startDate = Date()
            if reduceMotion {
                withAnimation(.easeOut(duration: 0.35)) { appeared = true }
                try? await Task.sleep(for: .milliseconds(700))
            } else {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.65)) { appeared = true }
                try? await Task.sleep(for: .milliseconds(1650))
            }
            onFinish()
        }
    }

    private func dancingLogo(at time: TimeInterval) -> some View {
        let wave1 = reduceMotion ? 0 : sin(time * 6.2)
        let wave2 = reduceMotion ? 0 : sin(time * 6.2 - 0.9)
        let wave3 = reduceMotion ? 0 : sin(time * 6.2 - 1.8)
        let waveSun = reduceMotion ? 0 : sin(time * 6.2 - 2.5)

        return HStack(alignment: .bottom, spacing: 10) {
            // Tall forest arch capsule
            UnevenRoundedRectangle(
                topLeadingRadius: 21,
                bottomLeadingRadius: 5,
                bottomTrailingRadius: 5,
                topTrailingRadius: 21
            )
            .fill(FlowTheme.ink)
            .frame(width: 40, height: 96)
            .offset(y: wave1 * -7)
            .rotationEffect(.degrees(wave1 * 3.2), anchor: .bottom)

            VStack(spacing: 8) {
                // Sunlit golden dot
                Circle()
                    .fill(sunColor)
                    .frame(width: 24, height: 24)
                    .scaleEffect(1 + waveSun * 0.1)
                    .offset(y: waveSun * -8)

                // Soft sage time block
                timeBlock(color: sageBlockColor)
                    .offset(x: wave2 * 3, y: wave2 * -5)
                    .rotationEffect(.degrees(wave2 * -3.5))

                // Warm terracotta time block
                timeBlock(color: amberBlockColor)
                    .offset(x: wave3 * -3, y: wave3 * -5)
                    .rotationEffect(.degrees(wave3 * 3.5))
            }
        }
        .padding(26)
        .background(FlowTheme.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 34))
        .shadow(color: FlowTheme.ink.opacity(0.06), radius: 18, y: 8)
    }

    private func timeBlock(color: Color) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: 6,
            bottomLeadingRadius: 6,
            bottomTrailingRadius: 15,
            topTrailingRadius: 15
        )
        .fill(color)
        .frame(width: 60, height: 29)
    }

    private func loadingDots(at time: TimeInterval) -> some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { index in
                let phase = reduceMotion ? 0 : sin(time * 6.2 - Double(index) * 0.75)
                Circle()
                    .fill(index == 1 ? amberBlockColor : FlowTheme.ink.opacity(0.45))
                    .frame(width: 7, height: 7)
                    .scaleEffect(1 + max(0, phase) * 0.45)
                    .offset(y: max(0, phase) * -4)
            }
        }
        .padding(.top, 2)
    }

    private var sunColor: Color {
        colorScheme == .dark ? Color(red: 0.94, green: 0.73, blue: 0.45) : Color(red: 0.89, green: 0.64, blue: 0.26)
    }
    private var sageBlockColor: Color {
        colorScheme == .dark ? Color(red: 0.31, green: 0.44, blue: 0.36) : Color(red: 0.83, green: 0.87, blue: 0.79)
    }
    private var amberBlockColor: Color {
        colorScheme == .dark ? Color(red: 0.88, green: 0.58, blue: 0.39) : Color(red: 0.73, green: 0.43, blue: 0.24)
    }
}
