import Foundation
import VaultKit
import os

/// A `DiskArbitrating` with scripted results per BSD name, injectable events and an optional hang.
public final class FakeDiskArbitration: DiskArbitrating {
    /// What an unmount or eject of one disk does.
    public enum Behavior: Sendable, Equatable {
        case result(DiskOperationResult)
        /// Never answers on its own; returns a dissent once the calling task is cancelled.
        case hang
    }

    /// One recorded call.
    public enum Call: Sendable, Equatable {
        case unmount(String)
        case eject(String)
    }

    private struct State: Sendable {
        var unmountBehaviors: [String: Behavior] = [:]
        var ejectBehaviors: [String: Behavior] = [:]
        var calls: [Call] = []
    }

    public let events: AsyncStream<DiskEvent>
    private let continuation: AsyncStream<DiskEvent>.Continuation
    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {
        (self.events, self.continuation) = AsyncStream.makeStream(of: DiskEvent.self)
    }

    public var calls: [Call] {
        return self.state.withLock { $0.calls }
    }

    /// Sets what unmounting the disk does. Disks without a behavior succeed.
    public func setUnmount(_ behavior: Behavior, for bsdName: String) -> Void {
        self.state.withLock { $0.unmountBehaviors[bsdName] = behavior }
    }

    /// Sets what ejecting the disk does. Disks without a behavior succeed.
    public func setEject(_ behavior: Behavior, for bsdName: String) -> Void {
        self.state.withLock { $0.ejectBehaviors[bsdName] = behavior }
    }

    public func send(_ event: DiskEvent) -> Void {
        self.continuation.yield(event)
    }

    public func finish() -> Void {
        self.continuation.finish()
    }

    public func unmount(bsdName: String) async -> DiskOperationResult {
        let behavior: Behavior = self.state.withLock { state in
            state.calls.append(.unmount(bsdName))
            return state.unmountBehaviors[bsdName] ?? .result(.success)
        }
        return await Self.perform(behavior)
    }

    public func eject(bsdName: String) async -> DiskOperationResult {
        let behavior: Behavior = self.state.withLock { state in
            state.calls.append(.eject(bsdName))
            return state.ejectBehaviors[bsdName] ?? .result(.success)
        }
        return await Self.perform(behavior)
    }

    private static func perform(_ behavior: Behavior) async -> DiskOperationResult {
        switch behavior {
            case .result(let result):
                return result
            case .hang:
                try? await Task.sleep(for: .seconds(86_400))
                return .dissented(status: -1)
        }
    }
}
