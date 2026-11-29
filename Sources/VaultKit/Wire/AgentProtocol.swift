import Foundation

/// The constants of the agent protocol.
public enum AgentProtocol {
    /// The protocol version both sides must speak. Version 2 added the timeout of `open` and `extend`.
    public static let version = 2
    public static let defaultServiceName = "com.panjas.vault-agent"

    /// `VAULT_AGENT_SERVICE` when set and non-empty, else `defaultServiceName`.
    public static func serviceName(environment: [String: String]) -> String {
        if let name = environment["VAULT_AGENT_SERVICE"] {
            if name.isEmpty == false {
                return name
            }
        }
        return Self.defaultServiceName
    }
}
