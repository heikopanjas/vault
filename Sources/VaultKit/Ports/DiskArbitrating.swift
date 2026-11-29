import Foundation

/// The port for DiskArbitration: unmount, eject and disk notifications.
public protocol DiskArbitrating: Sendable {
    func unmount(bsdName: String) async -> DiskOperationResult

    func eject(bsdName: String) async -> DiskOperationResult

    var events: AsyncStream<DiskEvent> { get }
}
