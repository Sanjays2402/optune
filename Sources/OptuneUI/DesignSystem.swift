import AppKit
import SwiftUI
import OptuneCore

/// Optune's design system: colours, type, spacing, motion and the few shared surfaces.
///
/// Solid, quiet surfaces with a hairline border. One accent, the one chosen in System Settings, for what
/// can be acted on or is selected. Green, orange and red only ever mean a state. DESIGN.md has the rules.
public enum OptuneDesign {

    public enum Spacing {
        public static let xxs: CGFloat = 2
        public static let xs:  CGFloat = 4
        public static let sm:  CGFloat = 8
        public static let md:  CGFloat = 12
        public static let lg:  CGFloat = 16
        public static let xl:  CGFloat = 20
        public static let xxl: CGFloat = 28
    }

    public enum Radius {
        public static let card: CGFloat = 12
        public static let group: CGFloat = 10
        public static let row: CGFloat = 7
        public static let pill: CGFloat = 999
    }

    /// Light and dark are chosen separately: in the dark, what is closer is lighter.
    public enum Palette {
        /// Behind everything.
        public static let canvas = dynamic(light: 0xF5F5F6, dark: 0x17181A)
        public static let sidebar = dynamic(light: 0xECECEE, dark: 0x1C1D20)
        /// Cards and groups.
        public static let surface = dynamic(light: 0xFFFFFF, dark: 0x222327)
        /// Chips and small controls on a surface.
        public static let control = dynamic(light: 0xF6F6F7, dark: 0x2B2C31)
        public static let border = dynamic(light: 0xE1E1E4, dark: 0x35373C)
        public static let leader = dynamic(light: 0x9A9CA3, dark: 0x8A8D95)
        // Text colours for a state, at least 4.5:1 on a surface.
        public static let positive = dynamic(light: 0x18794E, dark: 0x4CC38A)
        public static let warning = dynamic(light: 0xA35200, dark: 0xF1A10D)
        public static let danger = dynamic(light: 0xCD2B31, dark: 0xFF8589)

        private static func dynamic(light: UInt32, dark: UInt32) -> Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                               blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
            })
        }
    }

    public enum Motion {
        public static let snappy = Animation.spring(response: 0.32, dampingFraction: 0.85)
        public static let calm   = Animation.spring(response: 0.55, dampingFraction: 0.92)
        public static let glide  = Animation.easeInOut(duration: 0.18)
        public static let press  = Animation.easeOut(duration: 0.10)
    }

    /// SF Pro in one family. Semibold is for headings and values, not for emphasis in general.
    public enum Typography {
        public static let display = Font.system(size: 26, weight: .semibold)
        public static let title   = Font.system(size: 20, weight: .semibold)
        public static let title2  = Font.system(size: 16, weight: .semibold)
        public static let header  = Font.system(size: 13, weight: .semibold)
        public static let body    = Font.system(size: 13)
        public static let value   = Font.system(size: 13, weight: .medium).monospacedDigit()
        public static let caption = Font.system(size: 11).monospacedDigit()
        public static let footnote = Font.system(size: 10)
        public static let mono    = Font.system(size: 11, design: .monospaced)
        public static let section = Font.system(size: 11, weight: .semibold)
    }

    public enum Layer {
        /// hairline divider tint that adapts to dark/light modes.
        public static let divider = Palette.border
    }
}

// MARK: - Section header (uppercase tracked label)

public struct SectionHeader: View {
    public let title: String
    public init(_ title: String) { self.title = title }

    public var body: some View {
        Text(title)
            .font(OptuneDesign.Typography.section)
            .foregroundStyle(.secondary)
            .padding(.horizontal, OptuneDesign.Spacing.md)
            .padding(.top, OptuneDesign.Spacing.sm)
            .padding(.bottom, OptuneDesign.Spacing.xs)
    }
}

// MARK: - Inset group (Linear/macOS-style grouped list)

/// A grouped surface that hosts a vertical stack of `InsetRow`s with hairline
/// dividers between them.  Used to consolidate per-setting cards into a single
/// rounded surface — the modern macOS System Settings pattern.
public struct InsetGroup<Content: View>: View {
    public let content: Content
    public let tint: Color?

    public init(tint: Color? = nil, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
        }
        .surface(cornerRadius: OptuneDesign.Radius.group, tint: tint)
    }
}

/// Row inside an `InsetGroup`. Hairline divider above (except first) and 14×12
/// inset padding by default. Use `.divided()` on the *parent* to inject hairlines.
public struct InsetRow<Leading: View, Trailing: View>: View {
    public let title: String
    public let subtitle: String?
    @ViewBuilder public let leading: () -> Leading
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder leading: @escaping () -> Leading = { EmptyView() },
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.leading = leading
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: OptuneDesign.Spacing.md) {
            leading()
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(OptuneDesign.Typography.body)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(OptuneDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: OptuneDesign.Spacing.md)
            trailing()
        }
        .padding(.horizontal, OptuneDesign.Spacing.lg - 2)
        .padding(.vertical, OptuneDesign.Spacing.md)
    }
}

/// Hairline divider between rows in an `InsetGroup`.
public struct GroupDivider: View {
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(OptuneDesign.Layer.divider)
            .frame(height: 1)
            .padding(.leading, OptuneDesign.Spacing.lg + 26)
    }
}

// MARK: - Backgrounds

/// The plain canvas behind a page.
public struct PageBackground: View {
    public init() {}
    public var body: some View { OptuneDesign.Palette.canvas.ignoresSafeArea() }
}

// MARK: - Surfaces

/// A card: solid, one hairline, and just enough shadow in the light to lift it off the canvas.
public struct SurfaceModifier: ViewModifier {
    public var cornerRadius: CGFloat
    /// A state to draw attention to. Most cards have none.
    public var tint: Color?
    @Environment(\.colorScheme) private var scheme

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                shape.fill(OptuneDesign.Palette.surface)
                    .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.04), radius: 2, y: 1)
                if let tint { shape.fill(tint.opacity(0.06)) }
            }
            .overlay(shape.strokeBorder(tint?.opacity(0.35) ?? OptuneDesign.Palette.border, lineWidth: 1))
    }
}

public extension View {
    func surface(cornerRadius: CGFloat = OptuneDesign.Radius.card, tint: Color? = nil) -> some View {
        modifier(SurfaceModifier(cornerRadius: cornerRadius, tint: tint))
    }

    /// A padded surface.
    func card(tint: Color? = nil, padding: CGFloat = OptuneDesign.Spacing.lg) -> some View {
        self.padding(padding).surface(tint: tint)
    }

    /// Space after a section header and its `InsetGroup`.
    func sectionGroupSpacing() -> some View {
        padding(.bottom, OptuneDesign.Spacing.lg)
    }
}

// MARK: - Brand

/// The logo tile.
public struct BrandTile: View {
    public let size: CGFloat
    public init(size: CGFloat) { self.size = size }

    public var body: some View {
        MouseMark(height: size * 0.786)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous).fill(MouseMark.tile))
    }
}

// MARK: - Capability Pill

/// Translucent capability indicator — shown next to feature labels to communicate
/// state at a glance (e.g. "ON", "8000 dpi", "65%"). Animates the label change.
public struct CapabilityPill: View {
    public let text: String
    public let tone: Tone
    public let style: Style
    public enum Style { case filled, outline }
    public enum Tone {
        case neutral, accent, positive, warning, danger

        public var foreground: Color {
            switch self {
            case .neutral: return .secondary
            case .accent: return .primary
            case .positive: return OptuneDesign.Palette.positive
            case .warning: return OptuneDesign.Palette.warning
            case .danger: return OptuneDesign.Palette.danger
            }
        }

        public var background: Color {
            switch self {
            case .neutral, .accent: return OptuneDesign.Palette.control
            case .positive, .warning, .danger: return foreground.opacity(0.12)
            }
        }
    }

    public init(text: String, tone: Tone, style: Style = .filled) {
        self.text = text
        self.tone = tone
        self.style = style
    }

    public var body: some View {
        Text(text)
            .font(OptuneDesign.Typography.caption.weight(.medium))
            .foregroundStyle(tone.foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous)
                    .fill(style == .filled ? tone.background : Color.clear)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(OptuneDesign.Palette.border, lineWidth: style == .outline || tone == .neutral || tone == .accent ? 1 : 0)
            )
            .contentTransition(.numericText())
            .animation(OptuneDesign.Motion.snappy, value: text)
            .animation(OptuneDesign.Motion.snappy, value: tone.foreground)
    }
}

// MARK: - Connection chip (replaces old border-pill "Connected" badge)

/// Minimalist online/offline chip — single dot + label, no pill chrome.
/// Matches Linear / Raycast aesthetic.
public struct ConnectionChip: View {
    public let connected: Bool
    public let label: String

    public init(connected: Bool, label: String? = nil) {
        self.connected = connected
        self.label = label ?? (connected ? "Connected" : "Offline")
    }

    public var body: some View {
        HStack(spacing: 6) {
            StatusDot(tone: connected ? .green : .red)
            Text(label)
                .font(OptuneDesign.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Feature Row

/// Single capability/telemetry row inside a card. Used for Battery, DPI,
/// SmartShift, Buttons. A glyph, a label and a value.
public struct FeatureRow<Trailing: View>: View {
    public let symbol: String
    public let symbolTint: Color
    public let label: String
    public let secondary: String?
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        symbol: String,
        symbolTint: Color = .secondary,
        label: String,
        secondary: String? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.symbol = symbol
        self.symbolTint = symbolTint
        self.label = label
        self.secondary = secondary
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(symbolTint)
                .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(OptuneDesign.Typography.body)
                if let secondary {
                    Text(secondary)
                        .font(OptuneDesign.Typography.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            Spacer()
            trailing()
        }
    }
}

public extension FeatureRow where Trailing == EmptyView {
    init(
        symbol: String,
        symbolTint: Color = .secondary,
        label: String,
        secondary: String? = nil
    ) {
        self.init(symbol: symbol, symbolTint: symbolTint, label: label, secondary: secondary, trailing: { EmptyView() })
    }
}

// MARK: - Status Dot

public struct StatusDot: View {
    public enum Tone {
        case green, amber, red, gray
        public var color: Color {
            switch self {
            case .green: return OptuneDesign.Palette.positive
            case .amber: return OptuneDesign.Palette.warning
            case .red:   return OptuneDesign.Palette.danger
            case .gray:  return .secondary
            }
        }
    }

    public let tone: Tone

    public init(tone: Tone) { self.tone = tone }

    public var body: some View {
        Circle()
            .fill(tone.color)
            .frame(width: 7, height: 7)
    }
}

// MARK: - Keyboard shortcut glyph

/// Right-aligned `⌘R` style keyboard hint — used in menu rows for affordance.
public struct KeyHint: View {
    public let keys: [String]
    public init(_ keys: String...) { self.keys = keys }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(keys.indices, id: \.self) { i in
                Text(keys[i])
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 14)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
                    )
            }
        }
    }
}

// MARK: - Ghost button (subtle secondary action)

public struct GhostButtonStyle: ButtonStyle {
    public var tint: Color
    public init(tint: Color = .primary) { self.tint = tint }

    public func makeBody(configuration: Configuration) -> some View {
        GhostButtonBody(configuration: configuration, tint: tint)
    }
}

private struct GhostButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color
    @State private var hover = false
    private let shape = RoundedRectangle(cornerRadius: OptuneDesign.Radius.row, style: .continuous)

    var body: some View {
        configuration.label
            .font(OptuneDesign.Typography.body)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background {
                shape.fill(OptuneDesign.Palette.control)
                shape.fill(tint.opacity(configuration.isPressed ? 0.12 : (hover ? 0.06 : 0)))
            }
            .overlay(shape.strokeBorder(OptuneDesign.Palette.border, lineWidth: 1))
            .contentShape(shape)
            .foregroundStyle(tint)
            .onHover { hover = $0 }
            .animation(OptuneDesign.Motion.press, value: configuration.isPressed)
            .animation(OptuneDesign.Motion.glide, value: hover)
    }
}

public extension ButtonStyle where Self == GhostButtonStyle {
    static var ghost: GhostButtonStyle { GhostButtonStyle() }
    static func ghost(tint: Color) -> GhostButtonStyle { GhostButtonStyle(tint: tint) }
}

/// The one filled button of a view.
public struct ProminentButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(OptuneDesign.Typography.header)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: OptuneDesign.Radius.row, style: .continuous).fill(Color.accentColor))
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(OptuneDesign.Motion.press, value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == ProminentButtonStyle {
    static var prominentAction: ProminentButtonStyle { ProminentButtonStyle() }
}

// MARK: - Skeleton loader

/// Pulsing rounded placeholder used while telemetry is loading. More modern
/// than a static "Reading…" string + spinner combo.
public struct Skeleton: View {
    public let height: CGFloat
    public let cornerRadius: CGFloat
    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(height: CGFloat = 14, cornerRadius: CGFloat = 6) {
        self.height = height
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color.primary.opacity(0.06),
                        Color.primary.opacity(0.16),
                        Color.primary.opacity(0.06)
                    ],
                    startPoint: animate ? .leading : .trailing,
                    endPoint:   animate ? .trailing : .leading
                )
            )
            .frame(height: height)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                    animate = true
                }
            }
    }
}
