import Foundation

/// The agent's state as the `status` request reports it (spec 7.3).
public enum VaultStatus: Codable, Sendable, Equatable {
    case closed
    case open(VaultSession)
    /// An automatic close failed as busy and is being retried.
    case closing(VaultSession, holders: [HoldingProcess])
}
