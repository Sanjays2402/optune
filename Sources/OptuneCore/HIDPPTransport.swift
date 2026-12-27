import Foundation
import IOKit
import IOKit.hid

/// One HID++ 2.0 response received from the device.
///
/// Wire format (HID++ 2.0):
/// ```
/// [report_id][device_index][feature_index][func<<4 | swid][params...]
/// ```
/// `feature_index == 0xFF` flags an error reply; the failing call is encoded
/// in the next bytes. We do not try to decode HID++ 1.0 here.
public struct HIDPPResponse: Sendable, Equatable {
    public let reportID: UInt8
    public let deviceIndex: UInt8
    public let featureIndex: UInt8
    public let function: UInt8
    public let swID: UInt8
    public let params: [UInt8]
    public let raw: [UInt8]

    public var isError: Bool { featureIndex == 0xFF }

    /// Best-effort error code when `isError` is true.
    /// HID++ 2.0 error frame: `[reportID][devIdx][0xFF][failedFeatureIdx][failedFn|swID][errorCode]`.
    public var errorCode: UInt8? {
        guard isError, raw.count >= 6 else { return nil }
        return raw[5]
    }
}

/// Errors produced by the HID++ transport layer.
public enum HIDPPError: Error, CustomStringConvertible, Sendable {
    case deviceNotFound
    case openFailed(IOReturn)
    case sendFailed(IOReturn)
    case timeout
    case invalidResponse
    case errorResponse(featureIndex: UInt8, function: UInt8, errorCode: UInt8)
    case noFreeSoftwareID
    case closed

    public var description: String {
        switch self {
        case .deviceNotFound:
            return "Device not found in IOKit registry"
        case .openFailed(let r):
            return "IOHIDDeviceOpen failed (IOReturn=\(String(format: "0x%08X", r)))"
        case .sendFailed(let r):
            return "IOHIDDeviceSetReport failed (IOReturn=\(String(format: "0x%08X", r)))"
        case .timeout:
            return "Timed out waiting for HID++ response"
        case .invalidResponse:
            return "Invalid or short HID++ response"
        case .errorResponse(let f, let fn, let code):
            return "HID++ error: feature=0x\(String(f, radix: 16)) fn=0x\(String(fn, radix: 16)) code=0x\(String(code, radix: 16))"
        case .noFreeSoftwareID:
            return "All HID++ software-IDs in use; cannot send another request"
        case .closed:
            return "Transport is closed"
        }
    }
}

/// HID++ 2.0 transport over a single Logitech IOHIDDevice.
///
/// Send requests with `sendShort`/`sendLong`; the call awaits the matching
/// response correlated by software-ID (low nibble of byte 3 in the request).
/// Direct-paired devices (Bolt/Unifying paired or BLE) use `deviceIndex = 0xFF`.
///
/// Concurrency: state is guarded by a serial dispatch queue, and the IOHIDDevice
/// input callback re-enters that queue. This class is `@unchecked Sendable`.
public final class HIDPPTransport: @unchecked Sendable {

    private let device: IOHIDDevice
    private let queue = DispatchQueue(label: "io.github.sanjays2402.optune.hidpp", qos: .userInitiated)
    private let inbox: Inbox

    /// Pending continuations keyed by software-ID (1...15; 0 is reserved for hardware events).
    private var pending: [UInt8: Pending] = [:]
    private struct Pending {
        let key: HIDPPRequestKey
        let continuation: CheckedContinuation<HIDPPResponse, Error>
    }
    private var nextSWID: UInt8 = 1
    /// Which request last used a software ID, so that an old timeout cannot end a newer request.
    private var requestIDs: [UInt8: UInt64] = [:]
    private var nextRequestID: UInt64 = 0
    private var isOpen = false
    private var deviceIndex: UInt8 = 0xFF

    /// Subscribers to swID==0 hardware-initiated notifications (button events,
    /// thumb wheel diversion, gesture frames, host-switch notifications, etc.).
    /// Frames are delivered on the transport's serial queue.
    public typealias EventHandler = @Sendable (HIDPPResponse) -> Void
    private var eventSubscribers: [(token: UInt64, handler: EventHandler)] = []
    private var nextSubToken: UInt64 = 1

    /// Open the underlying IOHIDDevice and start input-report scheduling on the main run loop.
    public init(matching device: LogitechDevice) throws {
        guard let hidDevice = HIDPPTransport.findIOHIDDevice(matching: device) else {
            throw HIDPPError.deviceNotFound
        }
        self.device = hidDevice
        self.inbox = Inbox(device: hidDevice)

        let openResult = IOHIDDeviceOpen(hidDevice, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else { throw HIDPPError.openFailed(openResult) }
        isOpen = true
        inbox.owner = self

        IOHIDDeviceRegisterInputReportCallback(
            hidDevice,
            inbox.buffer,
            Inbox.size,
            HIDPPTransport.inputReportCallback,
            Unmanaged.passUnretained(inbox).toOpaque()
        )
        // IOKit may still deliver a report after IOHIDDeviceCancel returns. The handler runs once it no
        // longer will, and holding the inbox until then keeps the buffer and the callback context alive.
        let inbox = self.inbox
        IOHIDDeviceSetCancelHandler(hidDevice) {
            IOHIDDeviceClose(inbox.device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        // Use dispatch queue (works in CLI w/o active CFRunLoop).
        IOHIDDeviceSetDispatchQueue(hidDevice, queue)
        IOHIDDeviceActivate(hidDevice)
    }

    deinit {
        // No `queue.sync` here: the last reference can go away on the queue itself, and waiting for
        // the queue from the queue is a crash. Nobody else can reach the state any more.
        shutDown()
    }

    public func close() {
        queue.sync { shutDown() }
    }

    private func shutDown() {
        guard isOpen else { return }
        isOpen = false
        // Closing happens in the cancel handler. Do NOT call
        // IOHIDDeviceRegisterInputReportCallback(..., nil, nil) here: after IOHIDDeviceActivate, the
        // callback is owned by the dispatch queue and explicit deregister crashes inside IOKit.
        IOHIDDeviceCancel(device)
        // Fail any pending requests so callers don't hang.
        for (_, request) in pending { request.continuation.resume(throwing: HIDPPError.closed) }
        pending.removeAll()
        eventSubscribers.removeAll()
    }

    /// Subscribe to hardware-initiated HID++ notifications (swID==0). Returns a
    /// token; pass it back to `removeEventSubscriber(_:)` to unsubscribe.
    /// Handler runs on the transport's serial queue.
    @discardableResult
    public func addEventSubscriber(_ handler: @escaping EventHandler) -> UInt64 {
        return queue.sync {
            let token = nextSubToken
            nextSubToken &+= 1
            eventSubscribers.append((token, handler))
            return token
        }
    }

    /// Remove a previously-registered event subscriber by token.
    public func removeEventSubscriber(_ token: UInt64) {
        queue.sync {
            eventSubscribers.removeAll { $0.token == token }
        }
    }

    /// Send a 7-byte HID++ short request and await the correlated response.
    public func sendShort(
        featureIndex: UInt8,
        function: UInt8,
        params: [UInt8] = [],
        timeout: TimeInterval = 1.0
    ) async throws -> HIDPPResponse {
        try await send(
            reportID: HIDPP.reportShort,
            featureIndex: featureIndex,
            function: function,
            params: params,
            payloadSize: 6,
            timeout: timeout
        )
    }

    /// Send a 20-byte HID++ long request and await the correlated response.
    public func sendLong(
        featureIndex: UInt8,
        function: UInt8,
        params: [UInt8] = [],
        timeout: TimeInterval = 1.0
    ) async throws -> HIDPPResponse {
        try await send(
            reportID: HIDPP.reportLong,
            featureIndex: featureIndex,
            function: function,
            params: params,
            payloadSize: 19,
            timeout: timeout
        )
    }

    private func send(
        reportID: UInt8,
        featureIndex: UInt8,
        function: UInt8,
        params: [UInt8],
        payloadSize: Int,
        timeout: TimeInterval
    ) async throws -> HIDPPResponse {
        // Allocate sw-id, register continuation, then issue setReport.
        // We wrap in withCheckedThrowingContinuation; the runloop callback resumes us.
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HIDPPResponse, Error>) in
            queue.async { [self] in
                guard isOpen else {
                    continuation.resume(throwing: HIDPPError.closed)
                    return
                }
                guard let swID = allocateSWID() else {
                    continuation.resume(throwing: HIDPPError.noFreeSoftwareID)
                    return
                }
                let key = HIDPPRequestKey(featureIndex: featureIndex, functionAndSWID: (function << 4) | swID)
                pending[swID] = Pending(key: key, continuation: continuation)

                // Build payload: [devIdx][featureIdx][fn<<4|swid][params padded to size]
                var payload = [UInt8](repeating: 0, count: payloadSize)
                payload[0] = deviceIndex
                payload[1] = featureIndex
                payload[2] = key.functionAndSWID
                for (i, b) in params.prefix(payloadSize - 3).enumerated() {
                    payload[3 + i] = b
                }

                // IOHIDDeviceSetReport sends Output reports with the given report ID.
                let result = payload.withUnsafeBufferPointer { buf -> IOReturn in
                    IOHIDDeviceSetReport(
                        device,
                        kIOHIDReportTypeOutput,
                        CFIndex(reportID),
                        buf.baseAddress!,
                        CFIndex(payload.count)
                    )
                }
                if ProcessInfo.processInfo.environment["OPTUNE_HIDPP_DEBUG"] != nil {
                    let hex = ([reportID] + payload).map { String(format: "%02X", $0) }.joined(separator: " ")
                    FileHandle.standardError.write(Data("[hidpp tx] \(hex)  result=\(String(format: "0x%08X", result))\n".utf8))
                }
                if result != kIOReturnSuccess {
                    pending.removeValue(forKey: swID)
                    continuation.resume(throwing: HIDPPError.sendFailed(result))
                    return
                }

                // Schedule timeout on the same queue.
                let id = nextRequestID
                nextRequestID &+= 1
                requestIDs[swID] = id
                queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                    // The software ID may belong to a newer request by now.
                    guard let self, self.requestIDs[swID] == id else { return }
                    self.pending.removeValue(forKey: swID)?.continuation.resume(throwing: HIDPPError.timeout)
                }
            }
        }
    }

    private func allocateSWID() -> UInt8? {
        // Allocate the next free sw-id in 1...15 (skip 0 — reserved for HW events).
        for _ in 1...15 {
            let candidate = nextSWID
            nextSWID = nextSWID == 15 ? 1 : nextSWID + 1
            if pending[candidate] == nil { return candidate }
        }
        return nil
    }

    // MARK: - IOHID callback

    /// What IOKit writes to and calls back with. It outlives the transport for as long as IOKit needs it.
    private final class Inbox: @unchecked Sendable {
        static let size = 64
        let device: IOHIDDevice
        let buffer: UnsafeMutablePointer<UInt8>
        weak var owner: HIDPPTransport?

        init(device: IOHIDDevice) {
            self.device = device
            buffer = .allocate(capacity: Inbox.size)
            buffer.initialize(repeating: 0, count: Inbox.size)
        }

        deinit { buffer.deallocate() }
    }

    private static let inputReportCallback: IOHIDReportCallback = { context, _, _, _, reportID, report, length in
        guard let context, length > 0 else { return }
        guard let owner = Unmanaged<Inbox>.fromOpaque(context).takeUnretainedValue().owner else { return }
        let id = UInt8(truncatingIfNeeded: reportID)
        var full = Array(UnsafeBufferPointer(start: report, count: Int(length)))
        // Depending on the macOS version the report ID is in the report, or only in its own argument.
        if full.first != id { full.insert(id, at: 0) }
        if ProcessInfo.processInfo.environment["OPTUNE_HIDPP_DEBUG"] != nil {
            let hex = full.map { String(format: "%02X", $0) }.joined(separator: " ")
            FileHandle.standardError.write(Data("[hidpp rx] \(hex)\n".utf8))
        }
        owner.handleIncoming(full)
    }

    private func handleIncoming(_ raw: [UInt8]) {
        guard let frame = HIDPPFrame.decode(raw) else { return }
        queue.async { [self] in
            switch frame {
            case .event(let response):
                for subscriber in eventSubscribers { subscriber.handler(response) }
            case .reply(let key, let response):
                take(key)?.resume(returning: response)
            case .failure(let key, let code):
                take(key)?.resume(throwing: HIDPPError.errorResponse(
                    featureIndex: key.featureIndex, function: key.function, errorCode: code))
            }
        }
    }

    /// The request a reply belongs to. Every program that has the device open sees every reply, so the
    /// software ID alone could match the answer to a question another program asked.
    private func take(_ key: HIDPPRequestKey) -> CheckedContinuation<HIDPPResponse, Error>? {
        guard pending[key.swID]?.key == key else { return nil }
        return pending.removeValue(forKey: key.swID)?.continuation
    }

    // MARK: - Device discovery

    /// Look up the underlying IOHIDDevice for a `LogitechDevice` discovered via
    /// `HIDEnumerator`. We re-enumerate (rather than retain refs in the value
    /// type) to keep `LogitechDevice` `Sendable` and free of IOKit handles.
    private static func findIOHIDDevice(matching wanted: LogitechDevice) -> IOHIDDevice? {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: logitechVendorID,
            kIOHIDProductIDKey: wanted.productID
        ] as CFDictionary)
        // Don't open the manager here — `IOHIDDeviceOpen` later does the work.
        guard let raw = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, !raw.isEmpty else {
            return nil
        }
        // The very interface the enumerator saw, if it is still there.
        if let id = wanted.registryID, let same = raw.first(where: { HIDEnumerator.registryID(of: $0) == id }) {
            return same
        }
        // One physical device exposes several HID interfaces under the same
        // PID (mouse, keyboard, vendor HID++). Matching on PID alone could
        // open the keyboard interface, which never answers HID++ reports.
        // Narrow to the interface the enumerator actually saw.
        var candidates = raw
        if wanted.usagePage != 0 {
            let sameInterface = raw.filter { device in
                (IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsagePageKey as CFString) as? Int)
                    == wanted.usagePage
            }
            if !sameInterface.isEmpty { candidates = Set(sameInterface) }
        }
        // Prefer device whose location/serial matches if both available; else return first.
        if let serial = wanted.serialNumber {
            for d in candidates {
                let s = IOHIDDeviceGetProperty(d, kIOHIDSerialNumberKey as CFString) as? String
                if s == serial { return d }
            }
        }
        // No serial match (or none available): pick deterministically by IOKit location ID so
        // two identical devices don't swap places between polls. Set iteration order is not stable.
        func location(_ device: IOHIDDevice) -> Int {
            (IOHIDDeviceGetProperty(device, kIOHIDLocationIDKey as CFString) as? Int) ?? Int.max
        }
        return candidates.min { location($0) < location($1) }
    }
}
