import Foundation
import os

/// A value delivered at most once by several racing producers: the first `offer` wins, later ones are ignored.
///
/// Unlike a task group, waiting for it never waits for the losing producers, which matters when one of them is
/// a system call that cannot be cancelled, such as a DiskArbitration operation or an XPC exchange.
public final class FirstResult<Value: Sendable>: Sendable {
    private struct State: Sendable {
        var continuation: CheckedContinuation<Value, Never>?
        var value: Value?
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    /// The first offered value; suspends until one is offered.
    public func value() async -> Value {
        return await withCheckedContinuation { (continuation: CheckedContinuation<Value, Never>) in
            let early: Value? = self.state.withLock { state in
                if state.value == nil {
                    state.continuation = continuation
                }
                return state.value
            }
            early.map { continuation.resume(returning: $0) }
        }
    }

    /// Offers a value; only the first one counts.
    public func offer(_ value: Value) -> Void {
        // A waiter registers only while no value exists, so a waiter found here is resumed with the first value.
        let waiting: CheckedContinuation<Value, Never>? = self.state.withLock { state in
            if state.value == nil {
                state.value = value
            }
            return state.continuation.take()
        }
        waiting?.resume(returning: value)
    }
}
