import Foundation
import Testing
import VaultKit

@Suite struct AttachedImageTests {
    private static let unreadable = VaultError.hdiutilFailed(status: 0, message: "unreadable plist")

    @Test func attachOfAMountedImage() throws {
        let image = try AttachedImage.decodeAttach(Fixture.data("attach"), imagePath: Fixture.imagePath)
        #expect(image == AttachedImage(imagePath: Fixture.imagePath, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Fixture.mountPoint))
    }

    @Test func attachWithoutMounting() throws {
        let image = try AttachedImage.decodeAttach(Fixture.data("attach-nomount"), imagePath: Fixture.imagePath)
        #expect(image == AttachedImage(imagePath: Fixture.imagePath, wholeDisk: "disk8", volumeDisk: nil, mountPoint: nil))
    }

    @Test func infoListsEveryAttachedImage() throws {
        let images = try AttachedImage.decodeInfo(Fixture.data("info-mounted"))
        #expect(images.map(\.wholeDisk) == ["disk4", "disk6", "disk8"])
        #expect(images.last == AttachedImage(imagePath: Fixture.imagePath, wholeDisk: "disk8", volumeDisk: "disk9s1", mountPoint: Fixture.mountPoint))
    }

    @Test func infoOfAnAttachedButUnmountedImage() throws {
        let images = try AttachedImage.decodeInfo(Fixture.data("info-unmounted"))
        #expect(images.last == AttachedImage(imagePath: Fixture.imagePath, wholeDisk: "disk8", volumeDisk: nil, mountPoint: nil))
    }

    @Test func infoLeavesOutImagesWithoutAWholeDisk() throws {
        let plist = try Fixture.plist([
            "images": [
                ["image-path": "/tmp/attaching.dmg", "system-entities": [["dev-entry": "/dev/disk3s1"]]],
                ["image-path": "/tmp/ready.dmg", "system-entities": [["dev-entry": "/dev/disk5"]]]
            ]
        ])
        let images = try AttachedImage.decodeInfo(plist)
        #expect(images == [AttachedImage(imagePath: URL(filePath: "/tmp/ready.dmg"), wholeDisk: "disk5", volumeDisk: nil, mountPoint: nil)])
    }

    @Test func entitiesNotNamedDiskAreIgnored() throws {
        let plist = try Fixture.plist(["system-entities": [["dev-entry": "/dev/rdisk2"], ["dev-entry": "/dev/disk7"]]])
        let image = try AttachedImage.decodeAttach(plist, imagePath: Fixture.imagePath)
        #expect(image.wholeDisk == "disk7")
    }

    @Test func garbageGivesUnreadablePlist() {
        #expect(throws: Self.unreadable) {
            try AttachedImage.decodeInfo(Data("not a plist".utf8))
        }
        #expect(throws: Self.unreadable) {
            try AttachedImage.decodeAttach(Data("not a plist".utf8), imagePath: Fixture.imagePath)
        }
    }

    @Test func missingKeysGiveUnreadablePlist() throws {
        let plist = try Fixture.plist(["images": [["image-path": "/tmp/x.dmg"]]])
        #expect(throws: Self.unreadable) {
            try AttachedImage.decodeInfo(plist)
        }
    }

    @Test func attachWithoutAWholeDiskGivesUnreadablePlist() throws {
        let plist = try Fixture.plist(["system-entities": [["dev-entry": "/dev/disk8s1"]]])
        #expect(throws: Self.unreadable) {
            try AttachedImage.decodeAttach(plist, imagePath: Fixture.imagePath)
        }
    }
}
