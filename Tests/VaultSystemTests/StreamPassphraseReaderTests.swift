import Darwin
import Foundation
import Testing
import VaultKit
import VaultSystem

@Suite struct StreamPassphraseReaderTests {
    /// Reads one passphrase from a pipe holding `input`, and returns its bytes.
    private static func read(_ input: [UInt8]) throws(PassphraseInputError) -> [UInt8] {
        var descriptors: [Int32] = [0, 0]
        pipe(&descriptors)
        defer {
            close(descriptors[0])
        }
        _ = write(descriptors[1], input, input.count)
        close(descriptors[1])
        let passphrase = try StreamPassphraseReader(fileDescriptor: descriptors[0]).readPassphrase(prompt: "ignored")
        return passphrase.withBytes { Array($0) }
    }

    @Test func readsOneLine() throws {
        #expect(try Self.read(Array("secret\nnext\n".utf8)) == Array("secret".utf8))
    }

    @Test func dropsATrailingCarriageReturn() throws {
        #expect(try Self.read(Array("secret\r\n".utf8)) == Array("secret".utf8))
    }

    @Test func readsUntilEOFWithoutANewline() throws {
        #expect(try Self.read(Array("secret".utf8)) == Array("secret".utf8))
    }

    @Test func readsTwoLinesInTurn() throws {
        var descriptors: [Int32] = [0, 0]
        pipe(&descriptors)
        defer {
            close(descriptors[0])
        }
        let input = Array("first\nsecond\n".utf8)
        _ = write(descriptors[1], input, input.count)
        close(descriptors[1])
        let reader = StreamPassphraseReader(fileDescriptor: descriptors[0])
        let first = try reader.readPassphrase(prompt: "").withBytes { Array($0) }
        let second = try reader.readPassphrase(prompt: "").withBytes { Array($0) }
        #expect(first == Array("first".utf8))
        #expect(second == Array("second".utf8))
    }

    @Test(arguments: [Array("\n".utf8), [], Array("\r\n".utf8)])
    func emptyInputIsEmpty(input: [UInt8]) {
        #expect(throws: PassphraseInputError.empty) {
            try Self.read(input)
        }
    }

    @Test func acceptsTheMaximumLength() throws {
        #expect(try Self.read([UInt8](repeating: 0x61, count: 1023) + [0x0D, 0x0A]).count == 1023)
    }

    @Test(arguments: [1024, 4000])
    func longerInputIsTooLong(length: Int) {
        #expect(throws: PassphraseInputError.tooLong) {
            try Self.read([UInt8](repeating: 0x61, count: length) + [0x0A])
        }
    }

    @Test func readErrorIsUnavailable() {
        #expect(throws: PassphraseInputError.unavailable("Bad file descriptor")) {
            _ = try StreamPassphraseReader(fileDescriptor: -1).readPassphrase(prompt: "")
        }
    }

    @Test func defaultsToStandardInput() {
        _ = StreamPassphraseReader()
    }
}
