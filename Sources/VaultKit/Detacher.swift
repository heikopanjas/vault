import Foundation

/// Closes an attached image: unmounts its volume, then ejects its whole disk, within a time limit (spec 5.2).
public struct Detacher: Sendable {
    /// The first of the two racing children to finish.
    private enum Outcome: Sendable {
        case finished(Result<Void, VaultError>)
        case timedOut
    }

    private let arbitrator: any DiskArbitrating
    private let inspector: any ProcessInspecting
    private let clock: any WallClock

    public init(arbitrator: any DiskArbitrating, inspector: any ProcessInspecting, clock: any WallClock) {
        self.arbitrator = arbitrator
        self.inspector = inspector
        self.clock = clock
    }

    /// Unmounts and ejects `image`. Throws `busy` with the holding processes, `diskArbitration` for any other
    /// dissent, and `timedOut` when the two steps take longer than `timeout`.
    public func detach(_ image: AttachedImage, timeout: Duration) async throws(VaultError) -> Void {
        let deadline = self.clock.now().adding(timeout)
        let outcome = await withTaskGroup(of: Outcome.self) { group in
            group.addTask {
                return .finished(await self.unmountThenEject(image))
            }
            group.addTask {
                try? await self.clock.sleep(until: deadline)
                return .timedOut
            }
            // Only the first child to finish counts; the other one is cancelled.
            var first = Outcome.timedOut
            for await outcome in group {
                first = outcome
                break
            }
            group.cancelAll()
            return first
        }
        switch outcome {
            case .finished(let result):
                try result.get()
            case .timedOut:
                throw VaultError.timedOut
        }
    }

    private func unmountThenEject(_ image: AttachedImage) async -> Result<Void, VaultError> {
        if let volumeDisk = image.volumeDisk {
            if let error = self.error(for: await self.arbitrator.unmount(bsdName: volumeDisk), image: image) {
                return .failure(error)
            }
        }
        if let error = self.error(for: await self.arbitrator.eject(bsdName: image.wholeDisk), image: image) {
            return .failure(error)
        }
        return .success(())
    }

    private func error(for result: DiskOperationResult, image: AttachedImage) -> VaultError? {
        switch result {
            case .success:
                return nil
            case .dissented(let status):
                if DiskArbitrationStatus.isBusy(status) == true {
                    return .busy(self.holders(of: image))
                }
                return .diskArbitration(status: status)
        }
    }

    /// The processes holding files on the image's volume, without this process, sorted by PID.
    private func holders(of image: AttachedImage) -> [HoldingProcess] {
        guard let mountPoint = image.mountPoint else {
            return []
        }
        let currentPID = self.inspector.currentPID
        return self.inspector.pids(usingVolumeAt: mountPoint.path(percentEncoded: false))
            .filter { $0 != currentPID }
            .sorted()
            .map { HoldingProcess(pid: $0, name: self.inspector.name(of: $0) ?? "?") }
    }
}
