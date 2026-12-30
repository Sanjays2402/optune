import SwiftUI

/// Optune's mark: the "O" drawn as a mouse with its wheel, in plain shapes. (Apple's SF Symbols licence
/// doesn't allow symbols in logos or icons, so the brand mark is drawn here instead.)
public struct MouseMark: View {
    public let height: CGFloat

    public init(height: CGFloat) { self.height = height }

    /// The colours of the app icon.
    static let tile = LinearGradient(colors: [Color(red: 1.00, green: 0.48, blue: 0.24), Color(red: 0.94, green: 0.32, blue: 0.10)],
                                     startPoint: .top, endPoint: .bottom)

    public var body: some View {
        ZStack(alignment: .top) {
            Capsule(style: .circular)
                .strokeBorder(Color.white, lineWidth: height * 0.136)
            Capsule(style: .circular)
                .fill(Color.white)
                .frame(width: height * 0.136, height: height * 0.262)
                .offset(y: height * 0.235)
        }
        .frame(width: height * 0.66, height: height)
    }
}
