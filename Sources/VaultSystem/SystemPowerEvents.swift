import Foundation
import IOKit.pwr_mgt
import VaultKit
import os

/// `PowerEventSource` over IOKit system power notifications.
///
/// "Can sleep" is allowed at once and never reaches the agent. "Will sleep" is delivered with an acknowledgement;
/// the adapter allows the sleep on its own after a fallback delay, whatever the agent does.
public final class SystemPowerEvents: PowerEventSource {
    /// The signature of `IORegisterForSystemPower`, injected so a test can make the registration fail.
    typealias Registration =
        @Sendable (
            UnsafeMutableRawPointer?, UnsafeMutablePointer<IONotificationPortRef?>?, IOServiceInterestCallback?, UnsafeMutablePointer<io_object_t>?
        ) -> io_connect_t

    /// `iokit_common_msg(0x270)`, `(0x280)` and `(0x300)`; the macros are not imported into Swift.
    static let canSystemSleep: UInt32 = 0xE000_0270
    static let systemWillSleep: UInt32 = 0xE000_0280
    static let systemHasPoweredOn: UInt32 = 0xE000_0300

    public let events: AsyncStream<PowerEvent>
    private let continuation: AsyncStream<PowerEvent>.Continuation
    private let fallbackDelay: Duration
    private let rootPort = OSAllocatedUnfairLock(initialState: io_connect_t(0))

    public convenience init() {
        self.init(fallbackDelay: .seconds(20), register: IORegisterForSystemPower)
    }

    init(fallbackDelay: Duration, register: Registration) {
        (self.events, self.continuation) = AsyncStream.makeStream(of: PowerEvent.self)
        self.fallbackDelay = fallbackDelay
        // IOKit calls back for the life of the process, so the callback context is retained for good.
        let context = Unmanaged.passRetained(self).toOpaque()
        var port: IONotificationPortRef?
        var notifier: io_object_t = 0
        let rootPort = register(context, &port, Self.callback, &notifier)
        self.rootPort.withLock { $0 = rootPort }
        port.map { IONotificationPortSetDispatchQueue($0, DispatchQueue(label: "com.panjas.vault.power")) }
    }

    /// Whether the registration for power notifications succeeded.
    public var isRegistered: Bool {
        return self.rootPort.withLock { $0 } != 0
    }

    /// Handles one IOKit power message; the C callback forwards here.
    func handle(messageType: UInt32, argument: UnsafeMutableRawPointer?) -> Void {
        let rootPort = self.rootPort.withLock { $0 }
        let notificationID = Int(bitPattern: argument)
        switch messageType {
            case Self.canSystemSleep:
                _ = IOAllowPowerChange(rootPort, notificationID)
            case Self.systemWillSleep:
                let acknowledgement = PowerChangeAcknowledgement(rootPort: rootPort, notificationID: notificationID)
                let fallbackDelay = self.fallbackDelay
                Task {
                    try? await Task.sleep(for: fallbackDelay)
                    acknowledgement.allow()
                }
                self.continuation.yield(.willSleep(acknowledgement))
            case Self.systemHasPoweredOn:
                self.continuation.yield(.hasPoweredOn)
            default:
                break
        }
    }

    static let callback: IOServiceInterestCallback = { context, _, messageType, argument in
        context.map { Unmanaged<SystemPowerEvents>.fromOpaque($0).takeUnretainedValue().handle(messageType: messageType, argument: argument) }
    }
}
