import Foundation

/// Decides when an open vault closes on its own: at its deadline, and again after a busy close (spec 5.2).
public struct AutoClosePolicy: Sendable, Equatable {
    /// Why the vault is being closed.
    public enum Trigger: String, Sendable, Codable {
        case deadline
        case retry
        case sleep
        case wake
        case screenLock
        case agentStop
    }

    /// What the agent's timer should do next.
    public enum Action: Sendable, Equatable {
        case idle
        case wait(until: Date)
        case detach(Trigger)
    }

    /// The longest single wait, so a changed wall clock is noticed within this time.
    public static let maximumWait: Duration = .seconds(30)

    public private(set) var deadline: Date?
    public private(set) var retryAt: Date?
    public private(set) var holders: [HoldingProcess]
    public private(set) var hasNotified: Bool

    public init() {
        self.deadline = nil
        self.retryAt = nil
        self.holders = []
        self.hasNotified = false
    }

    /// Begins a fresh session, on open, adopt and extend, and returns its deadline.
    @discardableResult
    public mutating func start(now: Date, timeout: Duration) -> Date {
        let deadline = now.adding(timeout)
        self.deadline = deadline
        self.retryAt = nil
        self.holders = []
        self.hasNotified = false
        return deadline
    }

    public func nextAction(now: Date) -> Action {
        guard let deadline = self.deadline else {
            return .idle
        }
        if let retryAt = self.retryAt {
            return Self.action(now: now, due: retryAt, trigger: .retry)
        }
        return Self.action(now: now, due: deadline, trigger: .deadline)
    }

    /// Records a busy close and schedules its retry. Returns `true` only for the first busy close of a session,
    /// which is when the user gets notified.
    public mutating func busy(now: Date, holders: [HoldingProcess], retryInterval: Duration) -> Bool {
        self.retryAt = now.adding(retryInterval)
        self.holders = holders
        let isFirst = self.hasNotified == false
        self.hasNotified = true
        return isFirst
    }

    /// Returns to the state without a session.
    public mutating func end() -> Void {
        self = AutoClosePolicy()
    }

    private static func action(now: Date, due: Date, trigger: Trigger) -> Action {
        if now >= due {
            return .detach(trigger)
        }
        return .wait(until: min(due, now.adding(Self.maximumWait)))
    }
}
