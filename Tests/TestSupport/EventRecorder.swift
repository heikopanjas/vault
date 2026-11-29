import Foundation
import os

/// Thrown when expected events did not arrive in time.
public struct EventTimeout: Error, Equatable {
    public init() {}
}

/// Reads a stream once, in the background, and keeps every element so a test can wait for the ones it expects.
///
/// Waiting never cancels the reading task: cancelling an `AsyncStream` iteration would end the stream for good.
public final class EventRecorder<Element: Sendable>: Sendable {
    private let recorded: OSAllocatedUnfairLock<[Element]>
    private let task: Task<Void, Never>

    public init(_ stream: AsyncStream<Element>) {
        let recorded = OSAllocatedUnfairLock(initialState: [Element]())
        self.recorded = recorded
        self.task = Task {
            for await element in stream {
                recorded.withLock { $0.append(element) }
            }
        }
    }

    deinit {
        self.task.cancel()
    }

    public var elements: [Element] {
        return self.recorded.withLock { $0 }
    }

    /// Polls every 10 ms until `condition` holds for the recorded elements; throws `EventTimeout` after `timeout`.
    public func wait(within timeout: Duration, until condition: ([Element]) -> Bool) async throws -> Void {
        let deadline = ContinuousClock.now + timeout
        while condition(self.elements) == false {
            if ContinuousClock.now >= deadline {
                throw EventTimeout()
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }
}
