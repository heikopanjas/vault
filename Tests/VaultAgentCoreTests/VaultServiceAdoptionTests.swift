import Foundation
import TestSupport
import Testing
import VaultAgentCore
import VaultKit

/// Adoption at agent start (spec 7.1 step 5).
@Suite struct VaultServiceAdoptionTests {
    @Test func mountedImageIsAdopted() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        await fixture.service.adoptIfMounted()
        #expect(await fixture.status().isOpen == true)
        #expect(fixture.log.notices.contains { $0.hasPrefix("adopted /Volumes/Vault") } == true)
    }

    @Test func attachedButUnmountedImageIsLeftAlone() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([ServiceFixture.unmounted])
        await fixture.service.adoptIfMounted()
        #expect(await fixture.status() == .closed)
        #expect(fixture.log.notices == ["/Users/tester/Vault.sparsebundle is attached but not mounted; left alone"])
    }

    @Test func nonMatchingImageIsIgnored() async {
        let fixture = ServiceFixture()
        fixture.images.setCurrentlyAttached([
            AttachedImage(imagePath: URL(filePath: "/tmp/other.dmg"), wholeDisk: "disk4", volumeDisk: "disk5s1", mountPoint: URL(filePath: "/Volumes/Other"))
        ])
        await fixture.service.adoptIfMounted()
        #expect(await fixture.status() == .closed)
    }

    @Test func noImageLeavesTheVaultClosed() async {
        let fixture = ServiceFixture()
        await fixture.service.adoptIfMounted()
        #expect(await fixture.status() == .closed)
    }

    @Test func invalidConfigurationIsLogged() async {
        let fixture = ServiceFixture(configuration: "color = blue")
        fixture.images.setCurrentlyAttached([ServiceFixture.mounted])
        await fixture.service.adoptIfMounted()
        #expect(await fixture.status() == .closed)
        #expect(fixture.log.errors == ["invalid configuration: vault.conf line 1: unknown key \"color\""])
    }
}
