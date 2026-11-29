import Foundation

/// A failed vault operation, as decided by VaultKit from the raw results of the ports.
public enum VaultError: Error, Sendable, Equatable {
    case imageExists(path: String)
    case notFound(path: String)
    case wrongPassphrase
    case busy([HoldingProcess])
    case timedOut
    /// `message` is the first non-empty line `hdiutil` wrote to stderr.
    case hdiutilFailed(status: Int32, message: String)
    case diskArbitration(status: Int32)
    case io(String)
}
