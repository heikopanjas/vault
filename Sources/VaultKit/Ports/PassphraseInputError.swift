import Foundation

/// A passphrase that could not be read.
public enum PassphraseInputError: Error, Sendable, Equatable {
    case empty
    /// More than 1023 bytes.
    case tooLong
    case unavailable(String)
}
