import Foundation

/// A process with an open file on the vault's volume, which makes a close fail as busy.
public struct HoldingProcess: Sendable, Equatable, Codable {
    public let pid: Int32
    public let name: String

    public init(pid: Int32, name: String) {
        self.pid = pid
        self.name = name
    }

    /// The holders as shown to the user, e.g. `Terminal (812), ssh (901)`.
    public static func listing(_ holders: [HoldingProcess]) -> String {
        return holders.map { "\($0.name) (\($0.pid))" }.joined(separator: ", ")
    }
}
