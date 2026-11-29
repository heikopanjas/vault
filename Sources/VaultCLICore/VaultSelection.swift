import Foundation
import VaultKit

/// Checks the vault name given to `open`, `close` or `status` against the configured vault.
///
/// There is one vault for now; a name only has to match it. Without a name the configured vault is meant.
enum VaultSelection {
    /// The exit status when `name` does not name the configured vault, or `nil` when the command may go on.
    static func failure(selecting name: String?, context: CLIContext) -> Int32? {
        guard let name else {
            return nil
        }
        let configuration: VaultConfiguration
        do {
            configuration = try VaultConfiguration.load(environment: context.environment, fileSystem: context.fileSystem, allowTestKeys: context.allowTestKeys)
        }
        catch {
            return CLIReport.configuration(error, context: context)
        }
        if configuration.name == name {
            return nil
        }
        return CLIReport.error("no vault named \(name); the configured vault is \(configuration.name)", context: context)
    }
}
