import Foundation

/// The vault passphrase, held in a private buffer that is wiped when the value ends.
///
/// `Passphrase` cannot be copied, is not `Sendable`, `Codable` or `CustomStringConvertible`, and has no API that
/// returns its contents as `String` or `Data`. Never wrap it in an optional: the conversion consumes it.
public struct Passphrase: ~Copyable {
    private let buffer: UnsafeMutableRawBufferPointer

    /// The passphrase length in bytes.
    public let count: Int

    /// Copies the bytes of `data`, then overwrites `data` with zeros.
    public init(consumingZeroing data: inout Data) {
        self.count = data.count
        self.buffer = data.withUnsafeMutableBytes { Self.copyThenZero($0) }
    }

    /// Copies `bytes`, then overwrites `bytes` with zeros.
    public init(consumingZeroing bytes: inout [UInt8]) {
        self.count = bytes.count
        self.buffer = bytes.withUnsafeMutableBytes { Self.copyThenZero($0) }
    }

    deinit {
        Self.zero(self.buffer)
        self.buffer.deallocate()
    }

    /// Calls `body` with the passphrase bytes. The pointer must not escape `body`.
    public func withBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        return try body(UnsafeRawBufferPointer(rebasing: self.buffer[0 ..< self.count]))
    }

    /// Compares two passphrases in time that depends only on their length.
    public func matches(_ other: borrowing Passphrase) -> Bool {
        if self.count != other.count {
            return false
        }
        var difference: UInt8 = 0
        for index in 0 ..< self.count {
            difference |= self.buffer[index] ^ other.buffer[index]
        }
        return difference == 0
    }

    /// Allocates a buffer holding a copy of `source`, then zeroes `source`.
    private static func copyThenZero(_ source: UnsafeMutableRawBufferPointer) -> UnsafeMutableRawBufferPointer {
        // At least one byte, so the buffer always has a base address to wipe.
        let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: max(source.count, 1), alignment: 1)
        buffer.copyMemory(from: UnsafeRawBufferPointer(source))
        Self.zero(source)
        return buffer
    }

    /// Overwrites `bytes` with zeros in a way the compiler may not optimize away.
    private static func zero(_ bytes: UnsafeMutableRawBufferPointer) -> Void {
        _ = memset_s(bytes.baseAddress, bytes.count, 0, bytes.count)
    }
}
