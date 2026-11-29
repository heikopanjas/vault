import Darwin
import Foundation
import TestSupport
import Testing
import VaultSystem

@Suite struct SystemSignalEventsTests {
    @Test func raisedSignalArrivesAsAnEvent() async throws {
        let source = SystemSignalEvents(signal: SIGUSR2)
        let recorder = EventRecorder(source.events)
        raise(SIGUSR2)
        try await recorder.wait(within: .seconds(2)) { $0.count == 1 }
    }
}
