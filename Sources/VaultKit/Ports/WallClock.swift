import Foundation

/// The port for wall-clock time.
public protocol WallClock: Sendable {
    func now() -> Date

    /// Returns at `deadline` in wall-clock time, also across system sleep.
    /// Throws `CancellationError` when the calling task is cancelled.
    func sleep(until deadline: Date) async throws -> Void
}
