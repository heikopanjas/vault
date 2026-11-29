import Foundation
import VaultKit
import os

/// An `AgentTransport` that answers with scripted replies in order and records every packet it receives.
public final class FakeAgentTransport: AgentTransport {
    /// What the next exchange does.
    public enum Answer: Sendable {
        case reply(AgentReply)
        case packet(AgentPacket)
        case failure(TransportError)
        /// Never answers on its own.
        case hang
    }

    private struct State: Sendable {
        var answers: [Answer] = []
        var packets: [AgentPacket] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init(_ answers: [Answer] = []) {
        self.state.withLock { $0.answers = answers }
    }

    public func enqueue(_ answer: Answer) -> Void {
        self.state.withLock { $0.answers.append(answer) }
    }

    public var packets: [AgentPacket] {
        return self.state.withLock { $0.packets }
    }

    /// The requests received, decoded.
    public var requests: [AgentRequest] {
        return self.packets.compactMap { try? AgentWire().request(from: $0).get() }
    }

    public func exchange(_ packet: AgentPacket) async throws(TransportError) -> AgentPacket {
        let answer: Answer = self.state.withLock { state in
            state.packets.append(packet)
            if state.answers.isEmpty == true {
                return .failure(TransportError(message: "unscripted exchange"))
            }
            return state.answers.removeFirst()
        }
        switch answer {
            case .reply(let reply):
                return (try? AgentWire().packet(for: reply)) ?? AgentPacket(json: Data(), secret: Data())
            case .packet(let packet):
                return packet
            case .failure(let error):
                throw error
            case .hang:
                try? await Task.sleep(for: .seconds(86_400))
                throw TransportError(message: "hung")
        }
    }
}
