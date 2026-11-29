import Foundation

/// DiskArbitration status codes VaultKit decides on. VaultKit does not import DiskArbitration, so a VaultSystem
/// test asserts that these match the framework's constants.
public enum DiskArbitrationStatus {
    /// `kDAReturnBusy`: a process holds a file on the volume.
    public static let busy = Int32(bitPattern: 0xF8DA_0002)
}
