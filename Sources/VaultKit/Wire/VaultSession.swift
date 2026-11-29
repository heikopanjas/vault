import Foundation

/// An open vault as the agent reports it: the image, where its volume is mounted, and when it closes.
public struct VaultSession: Codable, Sendable, Equatable {
    public let imagePath: String
    public let mountPoint: String
    /// The wall-clock time at which auto-close is due.
    public let deadline: Date

    public init(imagePath: String, mountPoint: String, deadline: Date) {
        self.imagePath = imagePath
        self.mountPoint = mountPoint
        self.deadline = deadline
    }
}
