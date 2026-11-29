import Foundation
import VaultKit

/// `EventSource` for the screen locking, observed through `DistributedNotificationCenter`.
public final class SystemScreenLockEvents: EventSource {
    public let events: AsyncStream<Void>

    /// - Parameter notificationName: The distributed notification to observe. Tests pass a unique name, so the
    ///   real agent never sees their notifications.
    public init(notificationName: String = "com.apple.screenIsLocked") {
        let (events, continuation) = AsyncStream.makeStream(of: Void.self)
        // The center keeps the observer for the life of the process, which is the life of the agent.
        _ = DistributedNotificationCenter.default().addObserver(forName: Notification.Name(notificationName), object: nil, queue: nil) { _ in
            continuation.yield()
        }
        self.events = events
    }
}
