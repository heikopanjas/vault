import Foundation

/// The agent's answer to a request.
public enum AgentReply: Codable, Sendable, Equatable {
    case opened(VaultSession)
    case closed
    case status(VaultStatus)
    case failure(AgentFailure)
}
