import Foundation

/// DiskArbitration status codes VaultKit decides on. VaultKit does not import DiskArbitration, so a VaultSystem
/// test asserts that these match what the framework reports.
public enum DiskArbitrationStatus {
    /// `kDAReturnBusy`.
    public static let busy = Int32(bitPattern: 0xF8DA_0002)
    /// `unix_err(EBUSY)`: what DiskArbitration reports when `umount(2)` fails because a process holds a file.
    public static let unixBusy = Int32(0xC000 | 16)

    /// Whether a dissent means the volume is in use.
    public static func isBusy(_ status: Int32) -> Bool {
        return status == Self.busy || status == Self.unixBusy
    }
}
