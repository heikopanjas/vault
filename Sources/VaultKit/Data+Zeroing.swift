import Foundation

extension Data {
    /// Overwrites every byte with zero in a way the compiler may not optimize away. Every holder of a packet's
    /// `secret` calls this on its own copy before releasing it.
    public mutating func zeroBytes() -> Void {
        self.withUnsafeMutableBytes { bytes in
            _ = memset_s(bytes.baseAddress, bytes.count, 0, bytes.count)
        }
    }
}
