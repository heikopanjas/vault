import Foundation
import Testing
import VaultSystem

@Suite struct SystemClockTests {
    @Test func nowIsTheCurrentTime() {
        #expect(abs(SystemClock().now().timeIntervalSinceNow) < 1)
    }

    @Test func sleepsUntilTheDeadline() async throws {
        let clock = SystemClock()
        let deadline = clock.now().addingTimeInterval(0.05)
        try await clock.sleep(until: deadline)
        #expect(clock.now() >= deadline)
    }

    @Test func pastDeadlineReturnsAtOnce() async throws {
        let started = ContinuousClock.now
        try await SystemClock().sleep(until: Date().addingTimeInterval(-10))
        #expect(ContinuousClock.now - started < .seconds(1))
    }

    @Test func cancellingTheTaskThrows() async {
        let sleeper = Task {
            try await SystemClock().sleep(until: Date().addingTimeInterval(60))
        }
        try? await Task.sleep(for: .milliseconds(50))
        sleeper.cancel()
        await #expect(throws: CancellationError.self) {
            try await sleeper.value
        }
    }

    @Test func sleepingInACancelledTaskThrows() async {
        let sleeper = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await SystemClock().sleep(until: Date().addingTimeInterval(60))
        }
        await #expect(throws: CancellationError.self) {
            try await sleeper.value
        }
    }
}
