import Foundation
import VaultKit
import os

/// A `PowerAcknowledging` that counts how often sleep was allowed.
public final class RecordingPowerAcknowledgement: PowerAcknowledging {
    private let count = OSAllocatedUnfairLock(initialState: 0)

    public init() {}

    public var allowCount: Int {
        return self.count.withLock { $0 }
    }

    public func allow() -> Void {
        self.count.withLock { $0 += 1 }
    }
}
