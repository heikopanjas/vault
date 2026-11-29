import Foundation

/// An invalid or unreadable `vault.conf`, with the 1-based line number when one line is at fault.
public struct ConfigurationError: Error, Sendable, Equatable, CustomStringConvertible {
    /// The line at fault, or `nil` for file-level errors such as an unreadable or non-UTF-8 file.
    public let line: Int?
    public let message: String

    public init(line: Int?, message: String) {
        self.line = line
        self.message = message
    }

    public var description: String {
        if let line = self.line {
            return "vault.conf line \(line): \(self.message)"
        }
        return "vault.conf: \(self.message)"
    }
}
