import Foundation

/// The one type XPC carries, in both directions. The passphrase travels as raw bytes in `secret`, never in `json`.
public struct AgentPacket: Codable, Sendable, Equatable {
    /// An `AgentEnvelope` or an `AgentReply`, JSON-encoded.
    public var json: Data
    /// The passphrase for `open`; empty otherwise. Every holder zeroes its copy before releasing it.
    public var secret: Data

    public init(json: Data, secret: Data) {
        self.json = json
        self.secret = secret
    }
}
