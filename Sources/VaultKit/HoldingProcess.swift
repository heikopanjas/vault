import Foundation

/// A process with an open file on the vault's volume, which makes a close fail as busy.
public struct HoldingProcess: Sendable, Equatable, Codable {
    public let pid: Int32
    public let name: String

    public init(pid: Int32, name: String) {
        self.pid = pid
        self.name = name
    }
}
