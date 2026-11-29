import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// Spec 7.3, state Closing: an automatic close failed as busy and is being retried.
@Suite struct VaultServiceClosingTests {
    @Test func retryBusyAgainStaysClosingWithoutANewNotification() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        try await fixture.eventually { fixture.runner.calls.count == 1 }
        let ejectsBefore = fixture.arbitrator.calls.count
        fixture.clock.advance(by: .seconds(60))
        try await fixture.eventually { fixture.arbitrator.calls.count > ejectsBefore }
        try await fixture.eventually { fixture.log.notices.filter { $0.hasPrefix("close (retry) busy") }.isEmpty == false }
        #expect(await fixture.status().isClosing == true)
        #expect(fixture.runner.calls.count == 1)
    }

    @Test func retrySucceeds() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        fixture.arbitrator.setUnmount(.result(.success), for: "disk9s1")
        fixture.clock.advance(by: .seconds(60))
        try await fixture.eventually { await fixture.status() == .closed }
        #expect(fixture.log.notices.last == "closed (retry)")
    }

    @Test func wakeDetachesAtOnce() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        fixture.arbitrator.setUnmount(.result(.success), for: "disk9s1")
        await fixture.service.handle(.hasPoweredOn)
        #expect(await fixture.status() == .closed)
        #expect(fixture.log.notices.last == "closed (wake)")
    }

    @Test func sleepAndLockDetach() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        let acknowledgement = RecordingPowerAcknowledgement()
        await fixture.service.handle(.willSleep(acknowledgement))
        #expect(await fixture.status().isClosing == true)
        #expect(acknowledgement.allowCount == 1)
        fixture.arbitrator.setUnmount(.result(.success), for: "disk9s1")
        await fixture.service.handle(.screenLocked)
        #expect(await fixture.status() == .closed)
    }

    @Test(arguments: [AgentRequest.open(timeoutMinutes: nil), .extend(timeoutMinutes: nil)])
    func openOrExtendStartsAFreshSession(request: AgentRequest) async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        let reply = await fixture.service.handle(request, secret: ServiceFixture.secret)
        guard case .opened(let session) = reply else {
            Issue.record("\(request) replied \(reply)")
            return
        }
        #expect(await fixture.status() == .open(session))
    }

    @Test func closeDetachesOrReportsBusy() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        #expect(await fixture.service.handle(.close, secret: Data()) == .failure(.busy(ServiceFixture.holders)))
        #expect(await fixture.status().isClosing == true)
        fixture.arbitrator.setUnmount(.result(.success), for: "disk9s1")
        #expect(await fixture.service.handle(.close, secret: Data()) == .closed)
        #expect(await fixture.status() == .closed)
    }

    @Test func externalDetachEndsTheSession() async throws {
        let fixture = ServiceFixture()
        try await fixture.openAndFailBusy()
        await fixture.service.handle(.diskDisappeared(bsdName: "disk8"))
        #expect(await fixture.status() == .closed)
    }
}
