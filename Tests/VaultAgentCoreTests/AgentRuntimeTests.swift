import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

@Suite struct AgentRuntimeTests {
    /// A runtime over a service fixture, with fake event sources a test drives.
    private struct Harness {
        let fixture = ServiceFixture()
        let disk: FakeDiskArbitration
        let power = FakePowerEvents()
        let screenLock = FakeEventSource()
        let stop = FakeEventSource()
        let runtime: AgentRuntime

        init(powerRegistered: Bool = true) {
            self.disk = self.fixture.arbitrator
            let sources = AgentRuntime.Sources(disk: self.disk, power: self.power, screenLock: self.screenLock, stop: self.stop)
            if powerRegistered == true {
                self.runtime = AgentRuntime(service: self.fixture.service, sources: sources, log: self.fixture.log, serviceName: "com.panjas.vault-agent.test")
            }
            else {
                self.runtime = AgentRuntime(service: self.fixture.service, sources: sources, log: self.fixture.log, serviceName: "com.panjas.vault-agent.test", powerRegistered: false)
            }
        }
    }

    /// Records the exit statuses passed to `onStop`.
    private final class StopRecorder: Sendable {
        private let recorder: EventRecorder<Int32>
        private let continuation: AsyncStream<Int32>.Continuation

        init() {
            let (stream, continuation) = AsyncStream.makeStream(of: Int32.self)
            self.recorder = EventRecorder(stream)
            self.continuation = continuation
        }

        var statuses: [Int32] {
            return self.recorder.elements
        }

        func record(_ status: Int32) -> Void {
            self.continuation.yield(status)
        }
    }

    @Test func startLogsAndAdopts() async {
        let harness = Harness()
        harness.fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        _ = await harness.runtime.start { _ in }
        #expect(harness.fixture.log.notices.first == "vault-agent \(VaultKitInfo.version) started, pid \(ProcessInfo.processInfo.processIdentifier), service com.panjas.vault-agent.test")
        #expect(await harness.fixture.status().isOpen == true)
    }

    @Test func failedPowerRegistrationIsLogged() async {
        let harness = Harness(powerRegistered: false)
        _ = await harness.runtime.start { _ in }
        #expect(harness.fixture.log.errors == ["cannot register for power notifications; the vault will not close before sleep"])
    }

    @Test func diskEventsReachTheService() async throws {
        let harness = Harness()
        _ = await harness.runtime.start { _ in }
        harness.fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        harness.disk.send(.volumeMounted(bsdName: "disk9s1"))
        try await harness.fixture.eventually { await harness.fixture.status().isOpen }
        harness.disk.send(.disappeared(bsdName: "disk8"))
        try await harness.fixture.eventually { await harness.fixture.status() == .closed }
    }

    @Test func powerEventsReachTheService() async throws {
        let harness = Harness()
        _ = await harness.runtime.start { _ in }
        try await harness.fixture.open()
        let acknowledgement = RecordingPowerAcknowledgement()
        harness.power.send(.hasPoweredOn)
        harness.power.send(.willSleep(acknowledgement))
        try await harness.fixture.eventually { acknowledgement.allowCount == 1 }
        #expect(await harness.fixture.status() == .closed)
    }

    @Test func screenLockReachesTheService() async throws {
        let harness = Harness()
        _ = await harness.runtime.start { _ in }
        try await harness.fixture.open()
        harness.screenLock.send()
        try await harness.fixture.eventually { await harness.fixture.status() == .closed }
    }

    @Test func stopClosesTheVaultThenExits() async throws {
        let harness = Harness()
        let stops = StopRecorder()
        _ = await harness.runtime.start { stops.record($0) }
        try await harness.fixture.open()
        harness.stop.send()
        try await harness.fixture.eventually { stops.statuses == [0] }
        #expect(await harness.fixture.status() == .closed)
        #expect(harness.fixture.log.notices.contains("closed (agentStop)") == true)
    }

    @Test func handlerAnswersRequests() async throws {
        let harness = Harness()
        let handler = await harness.runtime.start { _ in }
        let reply = try AgentWire().reply(from: await handler.handle(AgentWire().packet(for: .status, secret: Data())))
        #expect(reply == .status(.closed))
    }

    @Test func listenFailureIsLoggedAndExitsWith69() {
        struct ListenError: Error {}
        let harness = Harness()
        #expect(harness.runtime.listenFailed(ListenError()) == 69)
        #expect(harness.fixture.log.errors == ["cannot listen on com.panjas.vault-agent.test: ListenError()"])
    }
}
