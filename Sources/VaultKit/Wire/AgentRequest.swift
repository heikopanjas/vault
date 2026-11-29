import Foundation

/// A request from the CLI to the agent.
public enum AgentRequest: Codable, Sendable, Equatable {
    /// Carries the passphrase in the packet's `secret`.
    case open
    case extend
    case close
    case status
}
