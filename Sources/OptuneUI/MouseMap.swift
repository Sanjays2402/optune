import SwiftUI
import OptuneCore

/// A control of the mouse, and where to point at it.
public struct MouseHotspot: Identifiable, Hashable, Sendable {
    public enum Side: Sendable { case left, right }

    /// HID++ control ID.
    public let id: UInt16
    public let name: String
    /// Position on the photo, 0…1 in both axes.
    public let point: CGPoint
    public let side: Side
    /// Vertical position of the callout, 0…1 of the view height.
    public let labelY: CGFloat

    public init(id: UInt16, name: String, point: CGPoint, side: Side, labelY: CGFloat) {
        self.id = id
        self.name = name
        self.point = point
        self.side = side
        self.labelY = labelY
    }

    /// The controls of the mouse in `MousePhoto`, which faces the lower left.
    public static let standard: [MouseHotspot] = [
        .init(id: 0xC4, name: "Top button",     point: .init(x: 0.398, y: 0.255), side: .left,  labelY: 0.12),
        .init(id: 0x51, name: "Right click",    point: .init(x: 0.170, y: 0.420), side: .left,  labelY: 0.37),
        .init(id: 0x52, name: "Wheel click",    point: .init(x: 0.235, y: 0.505), side: .left,  labelY: 0.62),
        .init(id: 0x50, name: "Left click",     point: .init(x: 0.330, y: 0.640), side: .left,  labelY: 0.87),
        .init(id: 0x53, name: "Back",           point: .init(x: 0.722, y: 0.400), side: .right, labelY: 0.16),
        .init(id: 0x56, name: "Forward",        point: .init(x: 0.645, y: 0.525), side: .right, labelY: 0.48),
        .init(id: 0xC3, name: "Gesture button", point: .init(x: 0.825, y: 0.755), side: .right, labelY: 0.80),
    ]
}

/// The controls of a mouse and what each one does. Selecting a callout opens it for editing.
///
/// With a photo, every control is pointed at. Without one it is a plain grid, which works for any mouse.
public struct MouseMapView: View {
    public let hotspots: [MouseHotspot]
    /// What each control currently does, by CID (e.g. "Mission Control").
    public let actions: [UInt16: String]
    /// Controls currently held down on the real mouse.
    public let pressed: Set<UInt16>
    public let showsPhoto: Bool
    @Binding public var selected: UInt16?

    public init(hotspots: [MouseHotspot], actions: [UInt16: String], pressed: Set<UInt16> = [],
                showsPhoto: Bool = true, selected: Binding<UInt16?>) {
        self.hotspots = hotspots
        self.actions = actions
        self.pressed = pressed
        self.showsPhoto = showsPhoto
        self._selected = selected
    }

    public var body: some View {
        if showsPhoto {
            GeometryReader { photo(in: $0.size) }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: OptuneDesign.Spacing.sm)],
                      spacing: OptuneDesign.Spacing.sm) {
                ForEach(hotspots) { callout($0, alignment: .leading) }
            }
        }
    }

    private func photo(in size: CGSize) -> some View {
        let chip = max(116, min(190, size.width * 0.2))
        let width = min(size.width - 2 * chip - 32, size.height * 0.94 * MousePhoto.aspect)
        let height = width / MousePhoto.aspect
        let origin = CGPoint(x: (size.width - width) / 2, y: (size.height - height) / 2)
        func at(_ hs: MouseHotspot) -> CGPoint {
            CGPoint(x: origin.x + hs.point.x * width, y: origin.y + hs.point.y * height)
        }
        return ZStack(alignment: .topLeading) {
            MousePhoto()
                .frame(width: width, height: height)
                .position(x: size.width / 2, y: size.height / 2)
                .accessibilityHidden(true)

            ForEach(hotspots) { hs in
                let left = hs.side == .left
                let edge = CGPoint(x: left ? chip : size.width - chip, y: hs.labelY * size.height)
                Path { path in
                    path.move(to: edge)
                    path.addLine(to: CGPoint(x: edge.x + (left ? 14 : -14), y: edge.y))
                    path.addLine(to: at(hs))
                }
                .stroke(isLit(hs) ? tint(hs) : OptuneDesign.Palette.leader,
                        style: StrokeStyle(lineWidth: isLit(hs) ? 1.5 : 1, lineCap: .round, lineJoin: .round))
            }
            .accessibilityHidden(true)

            ForEach(hotspots) { hs in
                Circle()
                    .fill(isLit(hs) ? tint(hs) : .white)
                    .frame(width: isLit(hs) ? 11 : 8, height: isLit(hs) ? 11 : 8)
                    .overlay(Circle().strokeBorder(isLit(hs) ? .white : Color.black.opacity(0.35), lineWidth: isLit(hs) ? 2 : 1))
                    .frame(width: 26, height: 26)      // a target one can hit
                    .contentShape(Circle())
                    .onTapGesture { selected = hs.id }
                    .position(at(hs))
            }
            .accessibilityHidden(true)   // the callouts are the accessible controls

            ForEach(hotspots) { hs in
                callout(hs, alignment: hs.side == .left ? .trailing : .leading)
                    .frame(width: chip)
                    .position(x: hs.side == .left ? chip / 2 : size.width - chip / 2, y: hs.labelY * size.height)
            }
        }
        .animation(OptuneDesign.Motion.glide, value: selected)
        .animation(OptuneDesign.Motion.press, value: pressed)
    }

    private func isLit(_ hs: MouseHotspot) -> Bool { selected == hs.id || pressed.contains(hs.id) }
    private func tint(_ hs: MouseHotspot) -> Color { pressed.contains(hs.id) ? OptuneDesign.Palette.positive : .accentColor }

    private func callout(_ hs: MouseHotspot, alignment: HorizontalAlignment) -> some View {
        let action = actions[hs.id] ?? "Default"
        let shape = RoundedRectangle(cornerRadius: OptuneDesign.Radius.row, style: .continuous)
        return Button { selected = selected == hs.id ? nil : hs.id } label: {
            VStack(alignment: alignment, spacing: 1) {
                Text(hs.name).font(OptuneDesign.Typography.caption).foregroundStyle(.secondary)
                Text(action).font(OptuneDesign.Typography.value).lineLimit(2).truncationMode(.tail)
                    .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
            .background(shape.fill(OptuneDesign.Palette.control))
            .overlay(shape.strokeBorder(isLit(hs) ? tint(hs) : OptuneDesign.Palette.border, lineWidth: isLit(hs) ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help("\(hs.name): \(action)")
        .accessibilityLabel("\(hs.name), \(action)")
        .accessibilityValue(pressed.contains(hs.id) ? "pressed" : "")
        .accessibilityHint("Shows the settings for this control")
        .accessibilityAddTraits(selected == hs.id ? .isSelected : [])
    }
}
