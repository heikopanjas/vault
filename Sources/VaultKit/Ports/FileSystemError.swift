import Foundation

/// A failed file system operation, carrying the system's own message.
public struct FileSystemError: Error, Sendable, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}
