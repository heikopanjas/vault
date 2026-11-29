import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct VaultTests {
    private static let home = URL(filePath: "/Users/tester")
    private static let imageURL = URL(filePath: "/Users/tester/Vault.sparsebundle")
    private static let mountPoint = URL(filePath: "/Users/tester/mnt/vault")
    private static let attached = AttachedImage(imagePath: Self.imageURL, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Self.mountPoint)

    /// The parts a `Vault` is built from, kept so tests can script and inspect them.
    private struct Fixture {
        let images = FakeDiskImages()
        let fileSystem = InMemoryFileSystem(homeDirectory: VaultTests.home)
        let arbitrator = FakeDiskArbitration()
        let vault: Vault

        init(mountPoint: URL? = nil, imageExists: Bool = true) {
            var configuration = VaultConfiguration.defaults(home: VaultTests.home)
            configuration.mountPoint = mountPoint
            let detacher = Detacher(arbitrator: self.arbitrator, inspector: FakeProcessInspector(), clock: ManualClock())
            self.vault = Vault(configuration: configuration, images: self.images, detacher: detacher, fileSystem: self.fileSystem)
            if imageExists == true {
                self.fileSystem.addFile(at: VaultTests.imageURL, text: "")
            }
        }
    }

    private static func passphrase() -> Passphrase {
        var bytes = Array("test-passphrase".utf8)
        return Passphrase(consumingZeroing: &bytes)
    }

    // MARK: Image and attachment

    @Test(arguments: [true, false])
    func imageExistsReflectsTheFileSystem(exists: Bool) {
        let fixture = Fixture(imageExists: exists)
        #expect(fixture.vault.imageExists() == exists)
    }

    @Test func attachedImageMatchesThroughASymlink() async throws {
        let fixture = Fixture()
        let realPath = URL(filePath: "/Volumes/Data/Vault.sparsebundle")
        fixture.fileSystem.addSymlink(at: Self.imageURL, destination: realPath)
        let reported = AttachedImage(imagePath: realPath, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Self.mountPoint)
        let other = AttachedImage(imagePath: URL(filePath: "/tmp/other.dmg"), wholeDisk: "disk4", volumeDisk: nil, mountPoint: nil)
        fixture.images.setCurrentlyAttached([other, reported])
        let image = try await fixture.vault.attachedImage()
        #expect(image == reported)
    }

    @Test func attachedImageIsNilWithoutAMatch() async throws {
        let fixture = Fixture()
        fixture.images.setCurrentlyAttached([AttachedImage(imagePath: URL(filePath: "/tmp/other.dmg"), wholeDisk: "disk4", volumeDisk: nil, mountPoint: nil)])
        let image = try await fixture.vault.attachedImage()
        #expect(image == nil)
    }

    @Test func attachedImageIsNilWhenNothingIsAttached() async throws {
        let image = try await Fixture().vault.attachedImage()
        #expect(image == nil)
    }

    @Test func attachedImagePassesInfoFailuresOn() async {
        let fixture = Fixture()
        fixture.images.enqueueAttached(.failure(.timedOut))
        await #expect(throws: VaultError.timedOut) {
            try await fixture.vault.attachedImage()
        }
    }

    // MARK: Create

    @Test func createOnAnExistingImageFails() async {
        let fixture = Fixture(imageExists: true)
        await #expect(throws: VaultError.imageExists(path: "/Users/tester/Vault.sparsebundle")) {
            try await fixture.vault.create(volumeName: "Vault", passphrase: Self.passphrase())
        }
        #expect(fixture.images.calls.isEmpty == true)
    }

    @Test func createPassesTheVolumeName() async throws {
        let fixture = Fixture(imageExists: false)
        try await fixture.vault.create(volumeName: "Keys", passphrase: Self.passphrase())
        #expect(fixture.images.calls == [.create(image: Self.imageURL, volumeName: "Keys", passphrase: Array("test-passphrase".utf8))])
        #expect(VaultConfiguration.defaultName == "Vault")
    }

    @Test func createHandsThePassphraseToTheImages() async throws {
        let fixture = Fixture(imageExists: false)
        try await fixture.vault.create(volumeName: "Vault", passphrase: Self.passphrase())
        #expect(fixture.images.calls == [.create(image: Self.imageURL, volumeName: "Vault", passphrase: Array("test-passphrase".utf8))])
    }

    // MARK: Attach

    @Test func attachOnAMissingImageFails() async {
        let fixture = Fixture(imageExists: false)
        await #expect(throws: VaultError.notFound(path: "/Users/tester/Vault.sparsebundle")) {
            try await fixture.vault.attach(passphrase: Self.passphrase())
        }
        #expect(fixture.images.calls.isEmpty == true)
    }

    @Test func attachCreatesTheMountPointFirst() async throws {
        let fixture = Fixture(mountPoint: Self.mountPoint)
        fixture.images.enqueueAttach(.success(Self.attached))
        let image = try await fixture.vault.attach(passphrase: Self.passphrase())
        #expect(image == Self.attached)
        #expect(fixture.fileSystem.directoryExists(at: Self.mountPoint) == true)
        #expect(fixture.images.calls == [.attach(image: Self.imageURL, mountPoint: Self.mountPoint, passphrase: Array("test-passphrase".utf8))])
    }

    @Test func attachWithoutAMountPointLetsMacOSChoose() async throws {
        let fixture = Fixture(mountPoint: nil)
        fixture.images.enqueueAttach(.success(Self.attached))
        _ = try await fixture.vault.attach(passphrase: Self.passphrase())
        #expect(fixture.images.calls == [.attach(image: Self.imageURL, mountPoint: nil, passphrase: Array("test-passphrase".utf8))])
    }

    @Test func mountPointCreationFailureIsAnIOError() async {
        let fixture = Fixture(mountPoint: Self.mountPoint)
        fixture.fileSystem.failCreatingDirectory(at: Self.mountPoint, message: "Permission denied")
        await #expect(throws: VaultError.io("Permission denied")) {
            try await fixture.vault.attach(passphrase: Self.passphrase())
        }
        #expect(fixture.images.calls.isEmpty == true)
    }

    // MARK: Mount point and detach

    @Test func restrictMountPointSetsMode700() throws {
        let fixture = Fixture()
        try fixture.vault.restrictMountPoint(Self.attached)
        #expect(fixture.fileSystem.permissions(at: Self.mountPoint) == 0o700)
    }

    @Test func restrictMountPointFailureIsAnIOError() {
        let fixture = Fixture()
        fixture.fileSystem.failSettingPermissions(at: Self.mountPoint, message: "Operation not permitted")
        #expect(throws: VaultError.io("Operation not permitted")) {
            try fixture.vault.restrictMountPoint(Self.attached)
        }
    }

    @Test func restrictMountPointWithoutAMountedVolumeDoesNothing() throws {
        let fixture = Fixture()
        try fixture.vault.restrictMountPoint(AttachedImage(imagePath: Self.imageURL, wholeDisk: "disk8", volumeDisk: nil, mountPoint: nil))
        #expect(fixture.fileSystem.permissions(at: Self.mountPoint) == nil)
    }

    @Test func detachUsesTheDetacher() async throws {
        let fixture = Fixture()
        try await fixture.vault.detach(Self.attached, timeout: .seconds(15))
        #expect(fixture.arbitrator.calls == [.unmount("disk9s1"), .eject("disk8")])
    }
}
