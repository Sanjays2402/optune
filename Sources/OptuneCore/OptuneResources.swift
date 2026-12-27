import Foundation

/// Finds the files that belong to a target. `Bundle.module` ends the program when its bundle is not where
/// SwiftPM expects it, which is anywhere but inside a finished app. A missing file is no reason to crash.
public enum OptuneResources {
    private final class Token {}

    /// - Parameter target: the SwiftPM target the file belongs to, e.g. `OptuneCore`.
    public static func url(_ name: String, _ ext: String, in target: String) -> URL? {
        let main = Bundle.main
        // `optune` may be started through a link in /opt/homebrew/bin.
        let program = main.executableURL?.resolvingSymlinksInPath().deletingLastPathComponent()
        let code = Bundle(for: Token.self)
        let places: [URL?] = [
            main.resourceURL,
            main.bundleURL,
            program,
            program?.deletingLastPathComponent().appendingPathComponent("Resources"),
            code.resourceURL,
            code.bundleURL.deletingLastPathComponent(),   // next to the test bundle
        ]
        for place in places.compactMap({ $0 }) {
            let bundle = Bundle(url: place.appendingPathComponent("optune_\(target).bundle"))
            if let found = bundle?.url(forResource: name, withExtension: ext) { return found }
        }
        return nil
    }
}
