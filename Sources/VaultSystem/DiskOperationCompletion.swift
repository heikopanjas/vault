import Foundation
import VaultKit
import os

/// The result of one unmount or eject, delivered exactly once: by the DiskArbitration callback, or earlier by
/// cancellation of the calling task, in whichever order the two happen.
final class DiskOperationCompletion: Sendable {
    private struct State: Sendable {
        var continuation: CheckedContinuation<DiskOperationResult, Never>?
        var result: DiskOperationResult?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// Waits with `continuation`, or resumes it at once when a result already arrived.
    func wait(with continuation: CheckedContinuation<DiskOperationResult, Never>) -> Void {
        let early: DiskOperationResult? = self.state.withLock { state in
            if state.result == nil {
                state.continuation = continuation
            }
            return state.result
        }
        early.map { continuation.resume(returning: $0) }
    }

    /// Delivers the first result; later ones are ignored.
    func finish(_ result: DiskOperationResult) -> Void {
        let waiting: CheckedContinuation<DiskOperationResult, Never>? = self.state.withLock { state in
            if state.result == nil {
                state.result = result
            }
            return state.continuation.take()
        }
        waiting?.resume(returning: result)
    }
}
