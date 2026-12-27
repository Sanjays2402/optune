import SwiftUI
import OptuneCore

/// A real photograph of the mouse, cut out. MX Master 3S by Hayden Schiff, CC BY 4.0; background and logo
/// removed. See THIRD_PARTY_NOTICES.md.
public struct MousePhoto: View {
    @Environment(\.colorScheme) private var scheme

    /// Width divided by height.
    static let aspect: CGFloat = 1560.0 / 980.0

    private static let image: NSImage? =
        OptuneResources.url("mx-master-3s", "png", in: "OptuneUI").flatMap(NSImage.init(contentsOf:))

    public init() {}

    /// Whether the photo is a fair picture of a model. Showing somebody a different mouse helps nobody.
    public static func shows(_ modelName: String) -> Bool {
        image != nil && modelName.localizedCaseInsensitiveContains("MX Master")
    }

    public var body: some View {
        if let image = Self.image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(Self.aspect, contentMode: .fit)
                // A black mouse needs a little help on a dark surface.
                .brightness(scheme == .dark ? 0.07 : 0)
                .shadow(color: .black.opacity(scheme == .dark ? 0.55 : 0.22), radius: 14, y: 12)
        }
    }
}
