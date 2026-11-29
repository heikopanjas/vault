import Foundation
import VaultKit

/// A system event the agent forwards into `VaultService` (spec 7.2).
public enum ServiceEvent: Sendable {
    case diskMounted(bsdName: String)
    case diskDisappeared(bsdName: String)
    case willSleep(any PowerAcknowledging)
    case hasPoweredOn
    case screenLocked
}
