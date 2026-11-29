import Foundation
import TestSupport
import Testing
import VaultSystem

@Suite struct SystemScreenLockEventsTests {
    @Test func postedNotificationArrivesAsAnEvent() async throws {
        // A name unique to this test, so the real agent never sees it.
        let name = "com.panjas.vault.test.screenIsLocked.\(UUID().uuidString)"
        let source = SystemScreenLockEvents(notificationName: name)
        let recorder = EventRecorder(source.events)
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: nil, userInfo: nil, deliverImmediately: true)
        try await recorder.wait(within: .seconds(2)) { $0.count == 1 }
    }
}
