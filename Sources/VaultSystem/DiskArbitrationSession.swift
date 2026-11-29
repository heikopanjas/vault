import DiskArbitration
import Foundation
import VaultKit

/// Owns the DiskArbitration session, which is not `Sendable`, and runs unmount and eject on it.
actor DiskArbitrationSession {
    enum Operation: Sendable {
        case unmount
        case eject
    }

    /// The status for a BSD name DiskArbitration does not know.
    static let badArgument = Int32(truncatingIfNeeded: kDAReturnBadArgument)
    /// The status returned when the calling task is cancelled before DiskArbitration answers.
    static let cancelled = Int32(truncatingIfNeeded: kDAReturnError)

    /// Creates the disk object for a BSD name. Injected because DiskArbitration fails to only in theory.
    typealias DiskFactory = @Sendable (DASession, String) -> DADisk?

    private let session: DASession?
    private let makeDisk: DiskFactory

    init(continuation: AsyncStream<DiskEvent>.Continuation, makeDisk: @escaping DiskFactory) {
        self.makeDisk = makeDisk
        let session = DASessionCreate(kCFAllocatorDefault)
        let queue = DispatchQueue(label: "com.panjas.vault.diskarbitration")
        // The forwarder lives as long as the session's callbacks, which is the life of the agent.
        let context = Unmanaged.passRetained(DiskEventForwarder(continuation: continuation)).toOpaque()
        let keys = [kDADiskDescriptionVolumePathKey] as CFArray
        session.map { session in
            DARegisterDiskDescriptionChangedCallback(session, nil, keys, Self.descriptionChanged, context)
            DARegisterDiskDisappearedCallback(session, nil, Self.disappeared, context)
            DASessionSetDispatchQueue(session, queue)
        }
        self.session = session
    }

    /// Unmounts or ejects the disk. Returns at once with `cancelled` when the calling task is cancelled.
    func perform(_ operation: Operation, bsdName: String) async -> DiskOperationResult {
        guard let disk = self.session.flatMap({ self.makeDisk($0, bsdName) }) else {
            return .dissented(status: Self.badArgument)
        }
        let result = FirstResult<DiskOperationResult>()
        // The operation starts inside the handler, so a caller cancelled beforehand gets `cancelled` first.
        return await withTaskCancellationHandler {
            // Retained for the DiskArbitration callback, which releases it.
            let context = Unmanaged.passRetained(result).toOpaque()
            switch operation {
                case .unmount:
                    DADiskUnmount(disk, DADiskUnmountOptions(kDADiskUnmountOptionDefault), Self.finished, context)
                case .eject:
                    DADiskEject(disk, DADiskEjectOptions(kDADiskEjectOptionDefault), Self.finished, context)
            }
            return await result.value()
        } onCancel: {
            result.offer(.dissented(status: Self.cancelled))
        }
    }

    static func createDisk(session: DASession, bsdName: String) -> DADisk? {
        return DADiskCreateFromBSDName(kCFAllocatorDefault, session, bsdName)
    }

    private static let finished: DADiskUnmountCallback = { _, dissenter, context in
        let result: DiskOperationResult
        if let dissenter {
            result = .dissented(status: DADissenterGetStatus(dissenter))
        }
        else {
            result = .success
        }
        context.map { Unmanaged<FirstResult<DiskOperationResult>>.fromOpaque($0).takeRetainedValue().offer(result) }
    }

    private static let descriptionChanged: DADiskDescriptionChangedCallback = { disk, _, context in
        context.map { Unmanaged<DiskEventForwarder>.fromOpaque($0).takeUnretainedValue().descriptionChanged(disk) }
    }

    private static let disappeared: DADiskDisappearedCallback = { disk, context in
        context.map { Unmanaged<DiskEventForwarder>.fromOpaque($0).takeUnretainedValue().disappeared(disk) }
    }
}
