import VaultAgentCore
import VaultKit
@preconcurrency import XPC

enum XPCAgentListener {
    static func start(serviceName: String, handler: AgentRequestHandler) throws -> XPCListener {
        try XPCListener(service: serviceName) { request in
            request.accept { (message: XPCReceivedMessage) -> (any Encodable)? in
                let packet = try? message.decode(as: AgentPacket.self)
                Task { message.reply(await handler.handle(packet)) }
                return nil
            }
        }
    }
}
