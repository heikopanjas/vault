import Darwin
import Foundation
import VaultKit

/// `PassphraseReading` from a terminal: writes the prompt, turns echo off while reading and restores it on every
/// path. Replaces the libc passphrase function, which can only read the controlling terminal and so cannot be tested.
public struct TerminalPassphraseReader: PassphraseReading {
    private let path: String

    public init(path: String = "/dev/tty") {
        self.path = path
    }

    public func readPassphrase(prompt: String) throws(PassphraseInputError) -> Passphrase {
        let fileDescriptor = open(self.path, O_RDWR | O_NOCTTY)
        if fileDescriptor < 0 {
            throw PassphraseInputError.unavailable("cannot open \(self.path): \(String(cString: strerror(errno)))")
        }
        defer {
            close(fileDescriptor)
        }
        var original = termios()
        if tcgetattr(fileDescriptor, &original) != 0 {
            throw PassphraseInputError.unavailable("\(self.path) is not a terminal")
        }
        Self.write(prompt, to: fileDescriptor)
        var silent = original
        silent.c_lflag &= ~tcflag_t(ECHO)
        tcsetattr(fileDescriptor, TCSANOW, &silent)
        defer {
            tcsetattr(fileDescriptor, TCSANOW, &original)
            // The typed newline was not echoed, so end the prompt line here.
            Self.write("\n", to: fileDescriptor)
        }
        return try PassphraseLine.read(from: fileDescriptor)
    }

    private static func write(_ text: String, to fileDescriptor: Int32) -> Void {
        let bytes = Array(text.utf8)
        _ = Darwin.write(fileDescriptor, bytes, bytes.count)
    }
}
