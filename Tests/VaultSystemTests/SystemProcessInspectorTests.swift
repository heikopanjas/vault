import Darwin
import Foundation
import TestSupport
import Testing
import VaultSystem

@Suite(.serialized) struct SystemProcessInspectorTests {
    @Test func listsThisProcessWhileItHoldsAFileOnTheVolume() async throws {
        try await ThrowawayImage.with { image in
            let attached = try await image.attach()
            let mountPoint = try #require(attached.mountPoint)
            let file = mountPoint.appending(path: "held.txt")
            try Data("x".utf8).write(to: file)
            let handle = try FileHandle(forReadingFrom: file)
            let pids = SystemProcessInspector().pids(usingVolumeAt: mountPoint.path(percentEncoded: false))
            try handle.close()
            #expect(pids.contains(getpid()) == true)
        }
    }

    @Test func unusedPathHasNoProcesses() {
        #expect(SystemProcessInspector().pids(usingVolumeAt: "/nonexistent-volume-\(UUID().uuidString)").isEmpty == true)
    }

    @Test func namesProcesses() throws {
        let inspector = SystemProcessInspector()
        #expect(inspector.currentPID == getpid())
        let name = try #require(inspector.name(of: getpid()))
        #expect(name.isEmpty == false)
        #expect(inspector.name(of: Int32.max) == nil)
    }
}
