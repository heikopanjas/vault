import Foundation
import VaultAgentCore
import XPC

#if DEBUG
let allowTestKeys = true
#else
let allowTestKeys = false
#endif

let runtime = AgentRuntime.live(environment: ProcessInfo.processInfo.environment, allowTestKeys: allowTestKeys)
let handler = await runtime.start(onStop: { status in exit(status) })
let listener: XPCListener
do {
    listener = try XPCAgentListener.start(serviceName: runtime.serviceName, handler: handler)
}
catch {
    exit(runtime.listenFailed(error))
}
withExtendedLifetime(listener) {
    RunLoop.main.run()  // distributed notifications need the main run loop
}
