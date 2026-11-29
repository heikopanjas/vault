import Foundation

/// The one-line text of `vault status` (spec 8.3).
public enum StatusFormatter {
    public static func line(for status: VaultStatus, now: Date) -> String {
        switch status {
            case .closed:
                return "closed"
            case .open(let session):
                return "open at \(session.mountPoint) — auto-close in \(Self.minutesRemaining(until: session.deadline, now: now)) min"
            case .closing(let session, let holders):
                if holders.isEmpty == true {
                    return "open at \(session.mountPoint) — closing, retrying"
                }
                return "open at \(session.mountPoint) — closing, in use by \(HoldingProcess.listing(holders))"
        }
    }

    /// The remaining time in whole minutes, rounded up and at least 1.
    private static func minutesRemaining(until deadline: Date, now: Date) -> Int {
        let minutes = (deadline.timeIntervalSince(now) / 60).rounded(.up)
        return max(1, Int(minutes))
    }
}
