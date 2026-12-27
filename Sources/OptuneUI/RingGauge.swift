import SwiftUI

/// Circular battery gauge: the level as an arc and a number, and a bolt while charging.
public struct RingGauge: View {
    public let percent: Int
    public let charging: Bool
    public let size: CGFloat

    public init(percent: Int, charging: Bool = false, size: CGFloat = 44) {
        self.percent = percent
        self.charging = charging
        self.size = size
    }

    private var tint: Color {
        if charging { return OptuneDesign.Palette.positive }
        if percent <= 15 { return OptuneDesign.Palette.danger }
        if percent <= 30 { return OptuneDesign.Palette.warning }
        return OptuneDesign.Palette.positive
    }

    public var body: some View {
        let line = max(3, size * 0.08)
        ZStack {
            Circle().stroke(OptuneDesign.Palette.border, lineWidth: line)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(percent, 1), 100)) / 100)
                .stroke(tint, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -1) {
                if charging {
                    Image(systemName: "bolt.fill").font(.system(size: size * 0.2)).foregroundStyle(tint)
                }
                Text("\(percent)")
                    .font(.system(size: size * 0.32, weight: .semibold))
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
        .padding(line / 2)
    }
}
