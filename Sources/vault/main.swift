import Foundation
import VaultCLICore
import VaultKit

#if DEBUG
let allowTestKeys = true
#else
let allowTestKeys = false
#endif

let environment = ProcessInfo.processInfo.environment
let transport = XPCAgentTransport(serviceName: AgentProtocol.serviceName(environment: environment))
let context = CLIContext.live(transport: transport, allowTestKeys: allowTestKeys)
exit(await VaultCLI.run(arguments: Array(CommandLine.arguments.dropFirst()), context: context))
