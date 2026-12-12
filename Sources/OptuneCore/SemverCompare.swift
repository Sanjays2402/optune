import Foundation

/// Semver compare used by the update checker.
///
/// Strips a leading `v`/`V` and build metadata (`+sha.abc`), compares the
/// major/minor/patch components as integers, then orders pre-releases per
/// [SemVer §11](https://semver.org/#spec-item-11): a bare release outranks
/// any pre-release with the same numeric core, and pre-release identifiers
/// compare dot by dot (`1.0.0-rc.2` > `1.0.0-rc.1`, numeric identifiers
/// rank below alphanumeric ones, a shorter identifier list ranks below a
/// longer one it prefixes).
public enum SemverCompare {

    /// Returns `true` iff `a > b`.
    public static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let (aCore, aPre) = split(a)
        let (bCore, bPre) = split(b)
        let n = Swift.max(aCore.count, bCore.count)
        for i in 0..<n {
            let lhs = i < aCore.count ? aCore[i] : 0
            let rhs = i < bCore.count ? bCore[i] : 0
            if lhs > rhs { return true }
            if lhs < rhs { return false }
        }
        // Equal numeric core: a release outranks a pre-release.
        switch (aPre, bPre) {
        case (nil, nil): return false
        case (nil, _): return true
        case (_, nil): return false
        case let (aIDs?, bIDs?): return isPreRelease(aIDs, newerThan: bIDs)
        }
    }

    /// Strip leading `v`, pre-release, and build metadata; split the rest by `.`.
    public static func numericComponents(_ raw: String) -> [Int] {
        split(raw).core
    }

    /// Split a version into its numeric core and pre-release identifiers.
    /// Build metadata is dropped first, so a hyphen inside it
    /// (`1.2.3+build-7`) is never mistaken for a pre-release marker.
    private static func split(_ raw: String) -> (core: [Int], preRelease: [String]?) {
        var s = raw.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("v") || s.hasPrefix("V") { s.removeFirst() }
        if let plus = s.firstIndex(of: "+") { s = String(s[..<plus]) }
        var preRelease: [String]?
        if let dash = s.firstIndex(of: "-") {
            let tail = String(s[s.index(after: dash)...])
            preRelease = tail.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
            s = String(s[..<dash])
        }
        let core = s.split(separator: ".").map { Int($0) ?? 0 }
        return (core, preRelease)
    }

    private static func isPreRelease(_ a: [String], newerThan b: [String]) -> Bool {
        for i in 0..<Swift.min(a.count, b.count) {
            let lhs = a[i]
            let rhs = b[i]
            if lhs == rhs { continue }
            switch (Int(lhs), Int(rhs)) {
            case let (l?, r?): return l > r
            case (_?, nil): return false   // numeric ranks below alphanumeric
            case (nil, _?): return true
            case (nil, nil): return lhs > rhs
            }
        }
        return a.count > b.count
    }
}
