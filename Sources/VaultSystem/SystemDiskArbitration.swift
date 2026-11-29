import Foundation
import VaultKit

/// `DiskArbitrating` over a DiskArbitration session on a private serial queue.
public final class SystemDiskArbitration: DiskArbitrating {
    public let events: AsyncStream<DiskEvent>
    private let session: DiskArbitrationSession

    public convenience init() {
        self.init(makeDisk: DiskArbitrationSession.createDisk)
    }

    /// Lets a test make the disk lookup fail, which DiskArbitration itself does only in theory.
    init(makeDisk: @escaping DiskArbitrationSession.DiskFactory) {
        let (events, continuation) = AsyncStream.makeStream(of: DiskEvent.self)
        self.events = events
        self.session = DiskArbitrationSession(continuation: continuation, makeDisk: makeDisk)
    }

    public func unmount(bsdName: String) async -> DiskOperationResult {
        return await self.session.perform(.unmount, bsdName: bsdName)
    }

    public func eject(bsdName: String) async -> DiskOperationResult {
        return await self.session.perform(.eject, bsdName: bsdName)
    }
}
