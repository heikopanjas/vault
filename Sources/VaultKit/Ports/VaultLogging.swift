import Foundation

/// The port for the unified log.
public protocol VaultLogging: Sendable {
    func notice(_ message: String) -> Void

    func error(_ message: String) -> Void
}
