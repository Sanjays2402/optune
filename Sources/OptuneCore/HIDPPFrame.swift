import Foundation

/// What ties a reply to the request it answers: the feature, the function and the software ID.
struct HIDPPRequestKey: Equatable, Sendable {
    let featureIndex: UInt8
    /// `function << 4 | softwareID`, as it goes over the wire.
    let functionAndSWID: UInt8

    var function: UInt8 { functionAndSWID >> 4 }
    var swID: UInt8 { functionAndSWID & 0x0F }
}

/// An input report, decoded.
///
/// ```
/// reply:         [report][device][feature][fn<<4|sw][params…]
/// error (2.0):   [report][device][0xFF]   [feature] [fn<<4|sw][code]
/// error (1.0):   [report][device][0x8F]   [feature] [fn<<4|sw][code]
/// ```
/// An error puts 0xFF where the feature index normally is and moves everything else along by one byte, so
/// the software ID of the failed request is in byte 4, not byte 3.
enum HIDPPFrame: Equatable {
    /// Sent by the device on its own (software ID 0): a button, a gesture, a battery change.
    case event(HIDPPResponse)
    case reply(HIDPPRequestKey, HIDPPResponse)
    case failure(HIDPPRequestKey, code: UInt8)

    static func decode(_ raw: [UInt8]) -> HIDPPFrame? {
        guard raw.count >= 4, raw[0] == HIDPP.reportShort || raw[0] == HIDPP.reportLong else { return nil }
        if raw[2] == 0xFF || raw[2] == 0x8F {
            guard raw.count >= 6 else { return nil }
            return .failure(HIDPPRequestKey(featureIndex: raw[3], functionAndSWID: raw[4]), code: raw[5])
        }
        let key = HIDPPRequestKey(featureIndex: raw[2], functionAndSWID: raw[3])
        let response = HIDPPResponse(
            reportID: raw[0],
            deviceIndex: raw[1],
            featureIndex: raw[2],
            function: key.function,
            swID: key.swID,
            params: Array(raw.dropFirst(4)),
            raw: raw
        )
        return key.swID == 0 ? .event(response) : .reply(key, response)
    }
}
