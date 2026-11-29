import Foundation

/// A failed request as the agent reports it.
public enum AgentFailure: Error, Codable, Sendable, Equatable {
    case notFound(path: String)
    case wrongPassphrase
    case notOpen
    case busy([HoldingProcess])
    /// The `ConfigurationError.description`.
    case invalidConfiguration(String)
    case hdiutilFailed(String)
    case diskArbitration(Int32)
    case timedOut
    case versionMismatch(agent: Int)
    case internalError(String)
}

extension AgentFailure {
    /// Maps a `VaultError` case by case. `io` becomes `internalError`; `imageExists` never occurs in the agent and
    /// becomes `internalError` too.
    public init(_ error: VaultError) {
        switch error {
            case .imageExists(let path):
                self = .internalError("\(path) already exists")
            case .notFound(let path):
                self = .notFound(path: path)
            case .wrongPassphrase:
                self = .wrongPassphrase
            case .busy(let holders):
                self = .busy(holders)
            case .timedOut:
                self = .timedOut
            case .hdiutilFailed(_, let message):
                self = .hdiutilFailed(message)
            case .diskArbitration(let status):
                self = .diskArbitration(status)
            case .io(let message):
                self = .internalError(message)
        }
    }
}
