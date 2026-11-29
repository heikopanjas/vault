import Foundation

/// A DiskArbitration notification about a disk, by BSD name.
public enum DiskEvent: Sendable, Equatable {
    /// The disk's volume path became set.
    case volumeMounted(bsdName: String)
    case disappeared(bsdName: String)
}
