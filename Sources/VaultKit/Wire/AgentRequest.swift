import Foundation

/// A request from the CLI to the agent.
public enum AgentRequest: Codable, Sendable, Equatable {
    /// Carries the passphrase in the packet's `secret`. `timeoutMinutes` replaces the configured timeout for
    /// this session.
    case open(timeoutMinutes: Int?)
    /// `timeoutMinutes` replaces the configured timeout for the renewed session.
    case extend(timeoutMinutes: Int?)
    case close
    case status

    /// The session length the request asks for, in minutes, or `nil` for the configured timeout.
    public var timeoutMinutes: Int? {
        switch self {
            case .open(let minutes):
                return minutes
            case .extend(let minutes):
                return minutes
            case .close:
                return nil
            case .status:
                return nil
        }
    }
}
