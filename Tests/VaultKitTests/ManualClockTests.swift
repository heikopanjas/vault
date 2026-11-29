import Foundation
import TestSupport
import Testing
import VaultKit

/// The fake clock drives every timer test, so its own behavior is checked here.
@Suite struct ManualClockTests {
    @Test func advanceMovesNow() {
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1000))
        clock.advance(by: .milliseconds(1500))
        #expect(clock.now() == Date(timeIntervalSince1970: 1001.5))
    }

    @Test func pastDeadlineReturnsAtOnce() async throws {
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1000))
        try await clock.sleep(until: Date(timeIntervalSince1970: 999))
        #expect(clock.sleeperCount == 0)
    }

    @Test func sleeperResumesWhenTheDeadlineIsReached() async throws {
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1000))
        let sleeper = Task { try await clock.sleep(until: Date(timeIntervalSince1970: 1060)) }
        await clock.waitForSleepers(1)
        #expect(clock.nextDeadline == Date(timeIntervalSince1970: 1060))
        clock.advance(by: .seconds(59))
        #expect(clock.sleeperCount == 1)
        clock.advance(by: .seconds(1))
        try await sleeper.value
        #expect(clock.sleeperCount == 0)
    }

    @Test func cancellingASleeperThrows() async {
        let clock = ManualClock()
        let sleeper = Task { try await clock.sleep(until: clock.now().addingTimeInterval(60)) }
        await clock.waitForSleepers(1)
        sleeper.cancel()
        await #expect(throws: CancellationError.self) {
            try await sleeper.value
        }
        #expect(clock.sleeperCount == 0)
    }

    @Test func sleepingInACancelledTaskThrows() async {
        let clock = ManualClock()
        let sleeper = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await clock.sleep(until: clock.now().addingTimeInterval(60))
        }
        await #expect(throws: CancellationError.self) {
            try await sleeper.value
        }
        #expect(clock.sleeperCount == 0)
    }
}
