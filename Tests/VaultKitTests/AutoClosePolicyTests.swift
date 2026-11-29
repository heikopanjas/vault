import Foundation
import Testing
import VaultKit

@Suite struct AutoClosePolicyTests {
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)
    private static let holders = [HoldingProcess(pid: 812, name: "Terminal")]

    private static func started(timeout: Duration = .seconds(15 * 60)) -> AutoClosePolicy {
        var policy = AutoClosePolicy()
        policy.start(now: Self.start, timeout: timeout)
        return policy
    }

    @Test func idleWithoutASession() {
        #expect(AutoClosePolicy().nextAction(now: Self.start) == .idle)
    }

    @Test func waitsAreCappedAtThirtySeconds() {
        let policy = Self.started()
        #expect(policy.deadline == Self.start.addingTimeInterval(900))
        #expect(policy.nextAction(now: Self.start) == .wait(until: Self.start.addingTimeInterval(30)))
    }

    @Test func waitEndsAtADeadlineCloserThanThirtySeconds() {
        let policy = Self.started(timeout: .seconds(20))
        #expect(policy.nextAction(now: Self.start) == .wait(until: Self.start.addingTimeInterval(20)))
    }

    @Test(arguments: [0, 1, 60])
    func detachesAtAndAfterTheDeadline(secondsPast: Int) {
        let policy = Self.started()
        let now = Self.start.addingTimeInterval(900 + TimeInterval(secondsPast))
        #expect(policy.nextAction(now: now) == .detach(.deadline))
    }

    @Test func busyNotifiesOnlyOncePerSession() {
        var policy = Self.started()
        let now = Self.start.addingTimeInterval(900)
        #expect(policy.busy(now: now, holders: Self.holders, retryInterval: .seconds(60)) == true)
        #expect(policy.busy(now: now, holders: [], retryInterval: .seconds(60)) == false)
        #expect(policy.hasNotified == true)
        #expect(policy.holders.isEmpty == true)
    }

    @Test func retryDetachesAfterTheRetryInterval() {
        var policy = Self.started()
        let now = Self.start.addingTimeInterval(900)
        _ = policy.busy(now: now, holders: Self.holders, retryInterval: .seconds(60))
        #expect(policy.retryAt == now.addingTimeInterval(60))
        #expect(policy.nextAction(now: now) == .wait(until: now.addingTimeInterval(30)))
        #expect(policy.nextAction(now: now.addingTimeInterval(59)) == .wait(until: now.addingTimeInterval(60)))
        #expect(policy.nextAction(now: now.addingTimeInterval(60)) == .detach(.retry))
    }

    @Test func startAfterBusyBeginsAFreshSession() {
        var policy = Self.started()
        let now = Self.start.addingTimeInterval(900)
        _ = policy.busy(now: now, holders: Self.holders, retryInterval: .seconds(60))
        policy.start(now: now, timeout: .seconds(600))
        #expect(policy.deadline == now.addingTimeInterval(600))
        #expect(policy.retryAt == nil)
        #expect(policy.holders.isEmpty == true)
        #expect(policy.hasNotified == false)
    }

    @Test func endReturnsToTheInitialState() {
        var policy = Self.started()
        _ = policy.busy(now: Self.start, holders: Self.holders, retryInterval: .seconds(60))
        policy.end()
        #expect(policy == AutoClosePolicy())
    }

    @Test func triggersHaveStableNames() {
        let names = [AutoClosePolicy.Trigger.deadline, .retry, .sleep, .wake, .screenLock, .agentStop].map(\.rawValue)
        #expect(names == ["deadline", "retry", "sleep", "wake", "screenLock", "agentStop"])
    }
}
