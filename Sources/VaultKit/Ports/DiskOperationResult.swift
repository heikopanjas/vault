import Foundation

/// The raw outcome of a DiskArbitration unmount or eject.
public enum DiskOperationResult: Sendable, Equatable {
    case success
    case dissented(status: Int32)
}
