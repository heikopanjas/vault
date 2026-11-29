import Darwin
import Foundation
import Testing
import VaultKit
import VaultSystem

@Suite(.serialized) struct TerminalPassphraseReaderTests {
    /// A pseudo terminal: the test types into `primary`, the reader opens the path of the secondary side.
    private struct PseudoTerminal: Sendable {
        let primary: Int32
        let secondary: Int32
        let path: String

        init() throws {
            var primary: Int32 = 0
            var secondary: Int32 = 0
            var name = [CChar](repeating: 0, count: 128)
            try #require(openpty(&primary, &secondary, &name, nil, nil) == 0)
            self.primary = primary
            self.secondary = secondary
            self.path = String(decoding: name.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }

        func type(_ text: String) {
            let bytes = Array(text.utf8)
            _ = write(self.primary, bytes, bytes.count)
        }

        /// Everything the terminal showed so far.
        func output() -> String {
            var bytes = [UInt8](repeating: 0, count: 4096)
            let flags = fcntl(self.primary, F_GETFL)
            _ = fcntl(self.primary, F_SETFL, flags | O_NONBLOCK)
            let count = read(self.primary, &bytes, bytes.count)
            return String(decoding: bytes.prefix(max(count, 0)), as: UTF8.self)
        }

        func echoIsOn() -> Bool {
            var attributes = termios()
            tcgetattr(self.secondary, &attributes)
            return (attributes.c_lflag & tcflag_t(ECHO)) != 0
        }

        func close() {
            Darwin.close(self.primary)
            Darwin.close(self.secondary)
        }
    }

    @Test func readsWithThePromptAndRestoresEcho() throws {
        let terminal = try PseudoTerminal()
        defer {
            terminal.close()
        }
        terminal.type("secret\n")
        let passphrase = try TerminalPassphraseReader(path: terminal.path).readPassphrase(prompt: "Passphrase: ")
        let bytes = passphrase.withBytes { Array($0) }
        #expect(bytes == Array("secret".utf8))
        #expect(terminal.output().contains("Passphrase: ") == true)
        #expect(terminal.echoIsOn() == true)
    }

    @Test func emptyInputIsEmptyAndRestoresEcho() throws {
        let terminal = try PseudoTerminal()
        defer {
            terminal.close()
        }
        terminal.type("\n")
        #expect(throws: PassphraseInputError.empty) {
            _ = try TerminalPassphraseReader(path: terminal.path).readPassphrase(prompt: "Passphrase: ")
        }
        #expect(terminal.echoIsOn() == true)
    }

    @Test func oneThousandTwentyFourBytesAreTooLong() throws {
        let terminal = try PseudoTerminal()
        defer {
            terminal.close()
        }
        // Canonical mode keeps at most 1024 bytes per line, so the line is sent in raw mode.
        var raw = termios()
        tcgetattr(terminal.secondary, &raw)
        cfmakeraw(&raw)
        tcsetattr(terminal.secondary, TCSANOW, &raw)
        // The input queue holds about 1024 bytes, so typing happens while the reader drains it.
        Thread.detachNewThread {
            terminal.type(String(repeating: "a", count: 1024) + "\n")
        }
        #expect(throws: PassphraseInputError.tooLong) {
            _ = try TerminalPassphraseReader(path: terminal.path).readPassphrase(prompt: "")
        }
    }

    @Test func missingPathIsUnavailable() {
        #expect(throws: PassphraseInputError.unavailable("cannot open /nonexistent/tty: No such file or directory")) {
            _ = try TerminalPassphraseReader(path: "/nonexistent/tty").readPassphrase(prompt: "")
        }
    }

    @Test func nonTerminalIsUnavailable() {
        #expect(throws: PassphraseInputError.unavailable("/dev/null is not a terminal")) {
            _ = try TerminalPassphraseReader(path: "/dev/null").readPassphrase(prompt: "")
        }
    }

    @Test func defaultsToTheControllingTerminal() {
        _ = TerminalPassphraseReader()
    }
}
