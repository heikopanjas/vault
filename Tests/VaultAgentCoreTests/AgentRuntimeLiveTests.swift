import Darwin
import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// `AgentRuntime.live` over the real adapters (spec 11.7 case 4). It never touches the real configuration, agent or
/// screen: the configuration is a temp file, the stop signal is SIGUSR2 and the screen-lock name is unique.
@Suite(.serialized) struct AgentRuntimeLiveTests {
    @Test func liveRuntimeAnswersAndStopsOnItsSignal() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "vault-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: directory)
        }
        let configuration = directory.appending(path: "vault.conf")
        try Data("image = \(directory.path(percentEncoded: false))/none.sparsebundle\n".utf8).write(to: configuration)
        let runtime = AgentRuntime.live(
            environment: ["VAULT_CONFIG": configuration.path(percentEncoded: false)],
            allowTestKeys: true,
            stopSignal: SIGUSR2,
            screenLockName: "com.panjas.vault.test.screenIsLocked.\(UUID().uuidString)"
        )
        #expect(runtime.serviceName == "com.panjas.vault-agent")
        let (stops, continuation) = AsyncStream.makeStream(of: Int32.self)
        let recorder = EventRecorder(stops)
        let handler = await runtime.start { continuation.yield($0) }
        let reply = try AgentWire().reply(from: await handler.handle(AgentWire().packet(for: .status, secret: Data())))
        #expect(reply == .status(.closed))
        raise(SIGUSR2)
        try await recorder.wait(within: .seconds(2)) { $0 == [0] }
    }
}
