import Foundation

extension Date {
    /// The date `duration` later.
    public func adding(_ duration: Duration) -> Date {
        let (seconds, attoseconds) = duration.components
        return self.addingTimeInterval(Double(seconds) + Double(attoseconds) / 1e18)
    }
}
