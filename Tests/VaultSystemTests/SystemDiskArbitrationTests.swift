import DiskArbitration
import Foundation
import TestSupport
import Testing
import VaultKit

@testable import VaultSystem

@Suite(.serialized) struct SystemDiskArbitrationTests {
    @Test func busyStatusesMatchTheFramework() {
        #expect(DiskArbitrationStatus.busy == Int32(truncatingIfNeeded: kDAReturnBusy))
        #expect(DiskArbitrationStatus.unixBusy == 0xC000 | EBUSY)
    }

    @Test func mountUnmountAndEjectOfAThrowawayImage() async throws {
        let arbitration = SystemDiskArbitration()
        let recorder = EventRecorder(arbitration.events)
        try await ThrowawayImage.with { image in
            let attached = try await image.attach()
            let volumeDisk = try #require(attached.volumeDisk)
            try await recorder.wait(within: .seconds(2)) { $0.contains(.volumeMounted(bsdName: volumeDisk)) }
            // DiskArbitration may report the new volume path more than once; only the unmount must add no mount.
            let mountsBefore = recorder.elements.filter { $0 == .volumeMounted(bsdName: volumeDisk) }.count
            #expect(await arbitration.unmount(bsdName: volumeDisk) == .success)
            #expect(await arbitration.eject(bsdName: attached.wholeDisk) == .success)
            try await recorder.wait(within: .seconds(2)) { $0.contains(.disappeared(bsdName: attached.wholeDisk)) }
            #expect(recorder.elements.filter { $0 == .volumeMounted(bsdName: volumeDisk) }.count == mountsBefore)
        }
    }

    @Test func heldFileMakesUnmountBusy() async throws {
        let arbitration = SystemDiskArbitration()
        try await ThrowawayImage.with { image in
            let attached = try await image.attach()
            let mountPoint = try #require(attached.mountPoint)
            let volumeDisk = try #require(attached.volumeDisk)
            let file = mountPoint.appending(path: "held.txt")
            try Data("x".utf8).write(to: file)
            let handle = try FileHandle(forReadingFrom: file)
            let result = await arbitration.unmount(bsdName: volumeDisk)
            try handle.close()
            #expect(result == .dissented(status: DiskArbitrationStatus.unixBusy))
        }
    }

    @Test func ejectingAnUnknownDiskIsAnotherDissent() async {
        let result = await SystemDiskArbitration().eject(bsdName: "disk999")
        #expect(result != .success)
        guard case .dissented(let status) = result else {
            return
        }
        #expect(DiskArbitrationStatus.isBusy(status) == false)
    }

    @Test func failedDiskLookupIsABadArgument() async {
        let result = await SystemDiskArbitration(makeDisk: { _, _ in nil }).unmount(bsdName: "disk1")
        #expect(result == .dissented(status: Int32(truncatingIfNeeded: kDAReturnBadArgument)))
    }

    @Test func cancelledCallerReturnsAtOnce() async {
        let arbitration = SystemDiskArbitration()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await arbitration.unmount(bsdName: "disk999")
        }
        #expect(await task.value == .dissented(status: Int32(truncatingIfNeeded: kDAReturnError)))
    }
}
