import SwiftUI

/// Optune's own mouse mark — plain shapes, used for the logo tiles. (Apple's SF
/// Symbols licence doesn't allow symbols in logos or icons, so the brand mark
/// is drawn here instead.)
public struct MouseMark: View {
    public let height: CGFloat

    public init(height: CGFloat) { self.height = height }

    /// The colours of the app icon.
    static let tile = Color(red: 0.11, green: 0.12, blue: 0.14)
    static let wheel = Color(red: 1.00, green: 0.42, blue: 0.20)

    public var body: some View {
        let w = height * 0.66
        ZStack(alignment: .top) {
            Capsule(style: .continuous).fill(Color.white)
            Capsule(style: .continuous)
                .fill(Self.wheel)
                .frame(width: w * 0.17, height: height * 0.24)
                .offset(y: height * 0.16)
        }
        .frame(width: w, height: height)
    }
}
