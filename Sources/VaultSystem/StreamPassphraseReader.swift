import Darwin
import Foundation
import VaultKit

/// `PassphraseReading` from a stream such as stdin, for scripts and tests. The prompt is not shown.
public struct StreamPassphraseReader: PassphraseReading {
    private let fileDescriptor: Int32

    public init(fileDescriptor: Int32 = STDIN_FILENO) {
        self.fileDescriptor = fileDescriptor
    }

    public func readPassphrase(prompt: String) throws(PassphraseInputError) -> Passphrase {
        return try PassphraseLine.read(from: self.fileDescriptor)
    }
}
