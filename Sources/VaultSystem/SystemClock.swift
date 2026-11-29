import Dispatch
import Foundation
import VaultKit
import os

/// `WallClock` over `Date` and a `DispatchSourceTimer` scheduled on the wall clock, so a sleep keeps counting
/// while the Mac sleeps.
public struct SystemClock: WallClock {
    /// The suspended sleep, or the fact that it was cancelled before it could suspend.
    private struct Pending: Sendable {
        var continuation: CheckedContinuation<Void, any Error>?
        var isCancelled = false
    }

    public init() {}

    public func now() -> Date {
        return Date()
    }

    public func sleep(until deadline: Date) async throws -> Void {
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
        let pending = OSAllocatedUnfairLock(initialState: Pending())
        timer.setEventHandler {
            pending.withLock { $0.continuation.take() }?.resume()
        }
        timer.schedule(wallDeadline: Self.wallTime(deadline))
        // A dispatch source must be activated before it is released, also when the sleep is cancelled.
        defer {
            timer.cancel()
        }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let isCancelled = pending.withLock { state in
                    state.continuation = continuation
                    return state.isCancelled
                }
                // Activated only now, with the continuation in place, so an early fire is never lost.
                timer.activate()
                if isCancelled == true {
                    pending.withLock { $0.continuation.take() }?.resume(throwing: CancellationError())
                }
            }
        } onCancel: {
            pending.withLock { state in
                state.isCancelled = true
                return state.continuation.take()
            }?.resume(throwing: CancellationError())
        }
    }

    private static func wallTime(_ date: Date) -> DispatchWallTime {
        let interval = date.timeIntervalSince1970
        let seconds = interval.rounded(.down)
        return DispatchWallTime(timespec: timespec(tv_sec: Int(seconds), tv_nsec: Int((interval - seconds) * 1e9)))
    }
}
