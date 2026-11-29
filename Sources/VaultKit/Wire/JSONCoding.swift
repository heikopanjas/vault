import Foundation

/// JSON encoding and decoding, injected so tests can make either fail.
public protocol JSONCoding: Sendable {
    func encode<T: Encodable>(_ value: T) throws -> Data

    func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T
}
