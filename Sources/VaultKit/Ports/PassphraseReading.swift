import Foundation

/// The port for reading a passphrase from the terminal or from stdin.
public protocol PassphraseReading: Sendable {
    func readPassphrase(prompt: String) throws(PassphraseInputError) -> Passphrase
}
