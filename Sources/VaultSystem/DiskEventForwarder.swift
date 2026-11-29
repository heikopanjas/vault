import DiskArbitration
import Foundation
import VaultKit

/// Receives the DiskArbitration notification callbacks and forwards them into the event stream.
final class DiskEventForwarder: Sendable {
    private let continuation: AsyncStream<DiskEvent>.Continuation

    init(continuation: AsyncStream<DiskEvent>.Continuation) {
        self.continuation = continuation
    }

    /// A disk's description changed; only a volume path that became set is a mount.
    func descriptionChanged(_ disk: DADisk) -> Void {
        let description = DADiskCopyDescription(disk) as? [String: Any]
        if description?[kDADiskDescriptionVolumePathKey as String] != nil {
            _ = Self.bsdName(of: disk).map { self.continuation.yield(.volumeMounted(bsdName: $0)) }
        }
    }

    func disappeared(_ disk: DADisk) -> Void {
        _ = Self.bsdName(of: disk).map { self.continuation.yield(.disappeared(bsdName: $0)) }
    }

    private static func bsdName(of disk: DADisk) -> String? {
        return DADiskGetBSDName(disk).map { String(cString: $0) }
    }
}
