import Foundation
import VaultKit
import os

/// A `WallClock` that only moves when a test advances it. Sleepers resume when time reaches their deadline.
public final class ManualClock: WallClock {
    private struct Sleeper: Sendable {
        let deadline: Date
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State: Sendable {
        var now: Date
        var sleepers: [UUID: Sleeper] = [:]
        /// Sleeps cancelled before their continuation was registered.
        var cancelled: Set<UUID> = []
    }

    private let state: OSAllocatedUnfairLock<State>

    public init(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        self.state = OSAllocatedUnfairLock(initialState: State(now: now))
    }

    /// The number of tasks currently suspended in `sleep(until:)`.
    public var sleeperCount: Int {
        return self.state.withLock { $0.sleepers.count }
    }

    /// The earliest deadline any sleeper waits for.
    public var nextDeadline: Date? {
        return self.state.withLock { $0.sleepers.values.map(\.deadline).min() }
    }

    public func now() -> Date {
        return self.state.withLock { $0.now }
    }

    public func sleep(until deadline: Date) async throws -> Void {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let outcome: Result<Bool, CancellationError> = self.state.withLock { state in
                    if state.cancelled.remove(id) != nil {
                        return .failure(CancellationError())
                    }
                    if deadline <= state.now {
                        return .success(true)
                    }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return .success(false)
                }
                switch outcome {
                    case .failure(let error):
                        continuation.resume(throwing: error)
                    case .success(let isDue):
                        if isDue == true {
                            continuation.resume()
                        }
                }
            }
        } onCancel: {
            let sleeper: Sleeper? = self.state.withLock { state in
                if let sleeper = state.sleepers.removeValue(forKey: id) {
                    return sleeper
                }
                state.cancelled.insert(id)
                return nil
            }
            sleeper?.continuation.resume(throwing: CancellationError())
        }
    }

    /// Moves time forward and resumes every sleeper whose deadline has been reached.
    public func advance(by duration: Duration) -> Void {
        let seconds = Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        let due: [Sleeper] = self.state.withLock { state in
            state.now = state.now.addingTimeInterval(seconds)
            let now = state.now
            let dueIDs = state.sleepers.filter { $0.value.deadline <= now }.map(\.key)
            return dueIDs.compactMap { state.sleepers.removeValue(forKey: $0) }
        }
        for sleeper in due {
            sleeper.continuation.resume()
        }
    }

    /// Suspends until at least `count` tasks sleep on this clock, so a test can advance time without racing them.
    public func waitForSleepers(_ count: Int = 1) async -> Void {
        while self.sleeperCount < count {
            await Task.yield()
        }
    }
}
