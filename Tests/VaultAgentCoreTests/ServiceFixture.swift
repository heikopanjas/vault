import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// A `VaultService` built from fakes and a manual clock, with the configured image present and `Terminal (812)`
/// holding a file on the volume whenever an unmount is scripted to be busy.
final class ServiceFixture: Sendable {
    static let home = URL(filePath: "/Users/tester")
    static let configurationURL = URL(filePath: "/Users/tester/.config/vault/vault.conf")
    static let imageURL = URL(filePath: "/Users/tester/Vault.sparsebundle")
    static let mountPoint = URL(filePath: "/Volumes/Vault")
    static let mounted = AttachedImage(imagePath: ServiceFixture.imageURL, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: ServiceFixture.mountPoint)
    static let unmounted = AttachedImage(imagePath: ServiceFixture.imageURL, wholeDisk: "disk8", volumeDisk: nil, mountPoint: nil)
    static let holders = [HoldingProcess(pid: 812, name: "Terminal")]
    static let busy = DiskOperationResult.dissented(status: DiskArbitrationStatus.busy)
    static let secret = Data("test-passphrase".utf8)

    let images = FakeDiskImages()
    let arbitrator = FakeDiskArbitration()
    let fileSystem = InMemoryFileSystem(homeDirectory: ServiceFixture.home)
    let clock = ManualClock()
    let runner = FakeProcessRunner()
    let log = RecordingLog()
    let service: VaultService

    init(configuration: String = "") {
        self.fileSystem.addFile(at: Self.configurationURL, text: configuration)
        self.fileSystem.addFile(at: Self.imageURL, text: "")
        let inspector = FakeProcessInspector(currentPID: 4242, pidsByPath: ["/Volumes/Vault": [812]], namesByPID: [812: "Terminal"])
        self.service = VaultService(
            environment: [:],
            allowTestKeys: true,
            images: self.images,
            detacher: Detacher(arbitrator: self.arbitrator, inspector: inspector, clock: self.clock),
            fileSystem: self.fileSystem,
            clock: self.clock,
            notifier: Notifier(runner: self.runner, log: self.log),
            log: self.log
        )
    }

    func setConfiguration(_ text: String) -> Void {
        self.fileSystem.addFile(at: Self.configurationURL, text: text)
    }

    /// Opens the vault with an attach that succeeds and returns the session.
    @discardableResult
    func open() async throws -> VaultSession {
        self.images.enqueueAttach(.success(Self.mounted))
        let reply = await self.service.handle(.open(timeoutMinutes: nil), secret: Self.secret)
        guard case .opened(let session) = reply else {
            Issue.record("open replied \(reply)")
            throw EventTimeout()
        }
        return session
    }

    /// Opens the vault, then lets an automatic close at the deadline fail as busy, so the vault is closing.
    func openAndFailBusy() async throws -> Void {
        try await self.open()
        self.arbitrator.setUnmount(.result(Self.busy), for: "disk9s1")
        self.runner.enqueue(status: 0)
        await self.clock.waitForSleepers(1)
        self.clock.advance(by: .seconds(15 * 60))
        try await self.eventually { await self.status().isClosing }
    }

    func status() async -> VaultStatus {
        return await self.service.status
    }

    func detachCalls() -> Int {
        return self.arbitrator.calls.filter { $0 == .eject("disk8") }.count
    }

    /// Waits up to 2 s of real time for `condition`; the service's own time is the manual clock.
    func eventually(_ condition: () async -> Bool) async throws -> Void {
        let deadline = ContinuousClock.now + .seconds(2)
        while await condition() == false {
            if ContinuousClock.now >= deadline {
                Issue.record("condition not reached within 2 s")
                throw EventTimeout()
            }
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

extension VaultStatus {
    var isOpen: Bool {
        if case .open = self {
            return true
        }
        return false
    }

    var isClosing: Bool {
        if case .closing = self {
            return true
        }
        return false
    }
}
