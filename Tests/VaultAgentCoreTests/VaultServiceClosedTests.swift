import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// Spec 7.3, state Closed.
@Suite struct VaultServiceClosedTests {
    @Test func openAttachesAndStartsASession() async throws {
        let fixture = ServiceFixture()
        let session = try await fixture.open()
        #expect(session == VaultSession(imagePath: "/Users/tester/Vault.sparsebundle", mountPoint: "/Volumes/Vault", deadline: fixture.clock.now().addingTimeInterval(900)))
        #expect(await fixture.status() == .open(session))
        #expect(fixture.images.calls == [.attach(image: ServiceFixture.imageURL, mountPoint: nil, passphrase: Array("test-passphrase".utf8))])
        #expect(fixture.log.notices.contains { $0.hasPrefix("opened /Volumes/Vault, auto-close at ") } == true)
    }

    @Test func failedOpenStaysClosed() async {
        let fixture = ServiceFixture()
        fixture.images.enqueueAttach(.failure(.wrongPassphrase))
        #expect(await fixture.service.handle(.open(timeoutMinutes: nil), secret: ServiceFixture.secret) == .failure(.wrongPassphrase))
        #expect(await fixture.status() == .closed)
    }

    @Test func openWithoutAMountedVolumeDetachesAgain() async {
        let fixture = ServiceFixture()
        fixture.images.enqueueAttach(.success(ServiceFixture.unmounted))
        #expect(await fixture.service.handle(.open(timeoutMinutes: nil), secret: ServiceFixture.secret) == .failure(.internalError("the vault was attached but not mounted")))
        #expect(fixture.arbitrator.calls == [.eject("disk8")])
        #expect(await fixture.status() == .closed)
    }

    @Test func extendIsNotOpen() async {
        #expect(await ServiceFixture().service.handle(.extend(timeoutMinutes: nil), secret: Data()) == .failure(.notOpen))
    }

    @Test func closeIsAlreadyClosed() async {
        #expect(await ServiceFixture().service.handle(.close, secret: Data()) == .closed)
    }

    @Test func statusIsClosed() async {
        #expect(await ServiceFixture().service.handle(.status, secret: Data()) == .status(.closed))
    }

    @Test(arguments: [AgentRequest.open(timeoutMinutes: nil), .extend(timeoutMinutes: nil), .close, .status])
    func invalidConfigurationAnswersEveryRequest(request: AgentRequest) async {
        let fixture = ServiceFixture(configuration: "timeout = abc")
        let reply = await fixture.service.handle(request, secret: ServiceFixture.secret)
        #expect(reply == .failure(.invalidConfiguration("vault.conf line 1: timeout must be an integer from 1 to 1440")))
        #expect(fixture.images.calls.isEmpty == true)
    }

    @Test func mountOfTheConfiguredImageIsAdopted() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        await fixture.service.handle(.diskMounted(bsdName: "disk9s1"))
        #expect(await fixture.status().isOpen == true)
        #expect(fixture.log.notices.contains { $0.hasPrefix("adopted /Volumes/Vault") } == true)
    }

    @Test func mountOfAnotherVolumeIsIgnored() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        await fixture.service.handle(.diskMounted(bsdName: "disk5s1"))
        #expect(await fixture.status() == .closed)
    }

    @Test func mountOfAnUnmountedImageIsIgnored() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([ServiceFixture.unmounted])
        await fixture.service.handle(.diskMounted(bsdName: "disk9s1"))
        #expect(await fixture.status() == .closed)
    }

    @Test func mountWhileAttachedImagesCannotBeListedIsLogged() async {
        let fixture = ServiceFixture()
        fixture.images.enqueueAttached(.failure(.timedOut))
        await fixture.service.handle(.diskMounted(bsdName: "disk9s1"))
        #expect(await fixture.status() == .closed)
        #expect(fixture.log.errors == ["cannot list attached images: timedOut"])
    }

    @Test func timerSleepWakeAndLockDoNothing() async {
        let fixture = ServiceFixture()
        let acknowledgement = RecordingPowerAcknowledgement()
        await fixture.service.handle(.willSleep(acknowledgement))
        await fixture.service.handle(.hasPoweredOn)
        await fixture.service.handle(.screenLocked)
        await fixture.service.handle(.diskDisappeared(bsdName: "disk8"))
        #expect(acknowledgement.allowCount == 1)
        #expect(fixture.clock.sleeperCount == 0)
        #expect(fixture.arbitrator.calls.isEmpty == true)
        #expect(await fixture.status() == .closed)
    }

    @Test func stopWhileClosedReturnsAtOnce() async {
        let fixture = ServiceFixture()
        await fixture.service.stop()
        #expect(fixture.arbitrator.calls.isEmpty == true)
    }
}
