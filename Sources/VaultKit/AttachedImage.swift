import Foundation

/// An attached disk image as `hdiutil` reports it: its whole disk, and the volume when one is mounted.
public struct AttachedImage: Sendable, Equatable {
    /// The `system-entities` entry of an `hdiutil` plist.
    private struct Entity: Decodable {
        enum CodingKeys: String, CodingKey {
            case devEntry = "dev-entry"
            case mountPoint = "mount-point"
        }

        let devEntry: String
        let mountPoint: String?
    }

    /// One entry of `images` in `hdiutil info -plist`.
    private struct InfoImage: Decodable {
        enum CodingKeys: String, CodingKey {
            case imagePath = "image-path"
            case systemEntities = "system-entities"
        }

        let imagePath: String
        let systemEntities: [Entity]
    }

    /// The output of `hdiutil info -plist`.
    private struct InfoPlist: Decodable {
        let images: [InfoImage]
    }

    /// The output of `hdiutil attach -plist`, which names no image path.
    private struct AttachPlist: Decodable {
        enum CodingKeys: String, CodingKey {
            case systemEntities = "system-entities"
        }

        let systemEntities: [Entity]
    }

    /// The image file as `hdiutil` reports it. `Vault` resolves symlinks on both sides when matching.
    public let imagePath: URL
    /// The image's own whole disk, e.g. `disk4`: the lowest-numbered entity without a slice suffix.
    public let wholeDisk: String
    /// The BSD name of the entity that has a mount point.
    public let volumeDisk: String?
    /// `nil` when the image is attached but its volume is not mounted.
    public let mountPoint: URL?

    public init(imagePath: URL, wholeDisk: String, volumeDisk: String?, mountPoint: URL?) {
        self.imagePath = imagePath
        self.wholeDisk = wholeDisk
        self.volumeDisk = volumeDisk
        self.mountPoint = mountPoint
    }

    /// Decodes `hdiutil info -plist`. Images without a whole disk, such as one still attaching, are left out.
    public static func decodeInfo(_ plist: Data) throws(VaultError) -> [AttachedImage] {
        let info: InfoPlist
        do {
            info = try PropertyListDecoder().decode(InfoPlist.self, from: plist)
        }
        catch {
            throw Self.unreadablePlist
        }
        return info.images.compactMap { Self.image(at: URL(filePath: $0.imagePath), entities: $0.systemEntities) }
    }

    /// Decodes `hdiutil attach -plist` for the image that was attached.
    public static func decodeAttach(_ plist: Data, imagePath: URL) throws(VaultError) -> AttachedImage {
        let attach: AttachPlist
        do {
            attach = try PropertyListDecoder().decode(AttachPlist.self, from: plist)
        }
        catch {
            throw Self.unreadablePlist
        }
        if let image = Self.image(at: imagePath, entities: attach.systemEntities) {
            return image
        }
        throw Self.unreadablePlist
    }

    private static let unreadablePlist = VaultError.hdiutilFailed(status: 0, message: "unreadable plist")

    /// Builds the image from its entities, or `nil` when none of them is a whole disk.
    ///
    /// `hdiutil` lists the image's own disk and the APFS container synthesized on top of it, in an order that differs
    /// between `attach` and `info`. The image's disk is created first, so it has the lower number.
    private static func image(at imagePath: URL, entities: [Entity]) -> AttachedImage? {
        let wholeDisks = entities.compactMap { Self.wholeDiskNumber(Self.bsdName(of: $0)) }
        if let number = wholeDisks.min() {
            let volume = entities.first { $0.mountPoint != nil }
            return AttachedImage(
                imagePath: imagePath,
                wholeDisk: "disk\(number)",
                volumeDisk: volume.map { Self.bsdName(of: $0) },
                mountPoint: volume?.mountPoint.map { URL(filePath: $0) }
            )
        }
        return nil
    }

    /// The BSD name of an entity: its `dev-entry` without `/dev/`.
    private static func bsdName(of entity: Entity) -> String {
        return URL(filePath: entity.devEntry).lastPathComponent
    }

    /// The disk number of a whole disk such as `disk4`; `nil` for a slice such as `disk4s1`.
    private static func wholeDiskNumber(_ bsdName: String) -> Int? {
        guard bsdName.hasPrefix("disk") == true else {
            return nil
        }
        return Int(bsdName.dropFirst(4))
    }
}
