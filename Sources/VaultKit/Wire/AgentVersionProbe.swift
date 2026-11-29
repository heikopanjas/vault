import Foundation

/// The part of every request that is decoded first, so a version mismatch is detected before anything else.
public struct AgentVersionProbe: Codable, Sendable {
    public let version: Int
}
