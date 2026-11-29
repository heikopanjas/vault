import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct DetacherTests {
    private static let mountPoint = URL(filePath: "/Volumes/Vault")
    private static let mounted = AttachedImage(imagePath: URL(filePath: "/Users/tester/Vault.sparsebundle"), wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Self.mountPoint)
    private static let unmounted = AttachedImage(imagePath: URL(filePath: "/Users/tester/Vault.sparsebundle"), wholeDisk: "disk8", volumeDisk: nil, mountPoint: nil)
    private static let busy = DiskOperationResult.dissented(status: DiskArbitrationStatus.busy)

    /// Holders on the mount point: the test process itself (4242), an unnamed PID and two named ones, unsorted.
    private static let inspector = FakeProcessInspector(
        currentPID: 4242,
        pidsByPath: ["/Volumes/Vault": [901, 4242, 812, 77]],
        namesByPID: [812: "Terminal", 901: "ssh", 4242: "xctest"]
    )

    private static let expectedHolders = [HoldingProcess(pid: 77, name: "?"), HoldingProcess(pid: 812, name: "Terminal"), HoldingProcess(pid: 901, name: "ssh")]

    @Test func busyStatusesMatchDiskArbitration() {
        #expect(DiskArbitrationStatus.busy == -119_930_878)
        #expect(DiskArbitrationStatus.unixBusy == 49_168)
        #expect(DiskArbitrationStatus.isBusy(42) == false)
    }

    @Test func unixBusyUnmountAlsoNamesTheHolders() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setUnmount(.result(.dissented(status: DiskArbitrationStatus.unixBusy)), for: "disk9s1")
        await #expect(throws: VaultError.busy(Self.expectedHolders)) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        }
    }

    @Test func unmountsTheVolumeThenEjectsTheWholeDisk() async throws {
        let arbitrator = FakeDiskArbitration()
        try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        #expect(arbitrator.calls == [.unmount("disk9s1"), .eject("disk8")])
    }

    @Test func withoutAVolumeOnlyEjects() async throws {
        let arbitrator = FakeDiskArbitration()
        try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.unmounted, timeout: .seconds(15))
        #expect(arbitrator.calls == [.eject("disk8")])
    }

    @Test func busyUnmountNamesTheHoldersWithoutThisProcess() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setUnmount(.result(Self.busy), for: "disk9s1")
        await #expect(throws: VaultError.busy(Self.expectedHolders)) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        }
        #expect(arbitrator.calls == [.unmount("disk9s1")])
    }

    @Test func busyEjectNamesTheHolders() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setEject(.result(Self.busy), for: "disk8")
        await #expect(throws: VaultError.busy(Self.expectedHolders)) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        }
    }

    @Test func busyEjectWithoutAMountPointHasNoHolders() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setEject(.result(Self.busy), for: "disk8")
        await #expect(throws: VaultError.busy([])) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.unmounted, timeout: .seconds(15))
        }
    }

    @Test func otherUnmountDissentIsADiskArbitrationError() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setUnmount(.result(.dissented(status: -119_930_877)), for: "disk9s1")
        await #expect(throws: VaultError.diskArbitration(status: -119_930_877)) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        }
    }

    @Test func otherEjectDissentIsADiskArbitrationError() async {
        let arbitrator = FakeDiskArbitration()
        arbitrator.setEject(.result(.dissented(status: 42)), for: "disk8")
        await #expect(throws: VaultError.diskArbitration(status: 42)) {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: ManualClock()).detach(Self.mounted, timeout: .seconds(15))
        }
    }

    @Test(arguments: [true, false])
    func hangingArbitratorTimesOut(hangOnUnmount: Bool) async {
        let arbitrator = FakeDiskArbitration()
        if hangOnUnmount == true {
            arbitrator.setUnmount(.hang, for: "disk9s1")
        }
        else {
            arbitrator.setEject(.hang, for: "disk8")
        }
        let clock = ManualClock()
        let detach = Task {
            try await Detacher(arbitrator: arbitrator, inspector: Self.inspector, clock: clock).detach(Self.mounted, timeout: .seconds(15))
        }
        await clock.waitForSleepers(1)
        clock.advance(by: .seconds(14))
        #expect(clock.sleeperCount == 1)
        clock.advance(by: .seconds(1))
        await #expect(throws: VaultError.timedOut) {
            try await detach.value
        }
    }
}
