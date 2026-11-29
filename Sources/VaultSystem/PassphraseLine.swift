import Darwin
import Foundation
import VaultKit

/// Reads one passphrase line from a file descriptor, byte by byte, so nothing after the line is consumed.
enum PassphraseLine {
    static let maximumLength = 1023

    /// Reads up to the first `\n` or EOF and drops a trailing `\r`. Every buffer is zeroed on every path.
    static func read(from fileDescriptor: Int32) throws(PassphraseInputError) -> Passphrase {
        var bytes: [UInt8] = []
        // Enough room that appending never reallocates, which would leave a copy in freed memory.
        bytes.reserveCapacity(Self.maximumLength + 2)
        var byte: UInt8 = 0
        while true {
            let count = Darwin.read(fileDescriptor, &byte, 1)
            if count < 0 {
                Self.zero(&bytes)
                throw PassphraseInputError.unavailable(String(cString: strerror(errno)))
            }
            if count == 0 {
                break
            }
            if byte == 0x0A {
                break
            }
            bytes.append(byte)
            byte = 0
            if bytes.count > Self.maximumLength + 1 {
                Self.zero(&bytes)
                throw PassphraseInputError.tooLong
            }
        }
        if bytes.last == 0x0D {
            bytes[bytes.count - 1] = 0
            bytes.removeLast()
        }
        if bytes.count > Self.maximumLength {
            Self.zero(&bytes)
            throw PassphraseInputError.tooLong
        }
        if bytes.isEmpty == true {
            throw PassphraseInputError.empty
        }
        return Passphrase(consumingZeroing: &bytes)
    }

    private static func zero(_ bytes: inout [UInt8]) -> Void {
        bytes.withUnsafeMutableBytes { _ = memset_s($0.baseAddress, $0.count, 0, $0.count) }
    }
}
