import Foundation
import Testing

/// The `hdiutil` plists captured once from a throwaway image (spec 11.5 case 3), with user paths removed.
enum Fixture {
    static let imagePath = URL(filePath: "/private/tmp/vault-fixture/test.sparsebundle")
    static let mountPoint = URL(filePath: "/private/tmp/vault-fixture/mnt")

    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "plist", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    /// A plist built from a dictionary, for malformed and edge-case inputs.
    static func plist(_ object: Any) throws -> Data {
        return try PropertyListSerialization.data(fromPropertyList: object, format: .xml, options: 0)
    }
}
