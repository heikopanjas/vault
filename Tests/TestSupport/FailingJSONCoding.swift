import Foundation
import VaultKit
import os

/// A `JSONCoding` whose first encodes and decodes fail; after that it behaves like `FoundationJSONCoding`.
public final class FailingJSONCoding: JSONCoding {
    public struct Failure: Error {}

    private struct State: Sendable {
        var encodeFailures: Int
        var decodeFailures: Int
    }

    private let state: OSAllocatedUnfairLock<State>
    private let foundation = FoundationJSONCoding()

    /// - Parameters:
    ///   - encodeFailures: How many encodes fail before encoding works; `Int.max` fails them all.
    ///   - decodeFailures: How many decodes fail before decoding works.
    public init(encodeFailures: Int = Int.max, decodeFailures: Int = 0) {
        self.state = OSAllocatedUnfairLock(initialState: State(encodeFailures: encodeFailures, decodeFailures: decodeFailures))
    }

    public func encode<T: Encodable>(_ value: T) throws -> Data {
        let fails: Bool = self.state.withLock { state in
            if state.encodeFailures > 0 {
                state.encodeFailures -= 1
                return true
            }
            return false
        }
        if fails == true {
            throw Failure()
        }
        return try self.foundation.encode(value)
    }

    public func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let fails: Bool = self.state.withLock { state in
            if state.decodeFailures > 0 {
                state.decodeFailures -= 1
                return true
            }
            return false
        }
        if fails == true {
            throw Failure()
        }
        return try self.foundation.decode(type, from: data)
    }
}
