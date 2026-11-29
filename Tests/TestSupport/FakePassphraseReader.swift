import Foundation
import VaultKit
import os

/// A `PassphraseReading` that answers with scripted inputs in order and records the prompts.
public final class FakePassphraseReader: PassphraseReading {
    private struct State: Sendable {
        var inputs: [Result<[UInt8], PassphraseInputError>] = []
        var prompts: [String] = []
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    public init(_ inputs: [Result<[UInt8], PassphraseInputError>] = []) {
        self.state.withLock { $0.inputs = inputs }
    }

    /// A reader that answers with the given passphrases in order.
    public convenience init(passphrases: [String]) {
        self.init(passphrases.map { .success(Array($0.utf8)) })
    }

    public var prompts: [String] {
        return self.state.withLock { $0.prompts }
    }

    public func readPassphrase(prompt: String) throws(PassphraseInputError) -> Passphrase {
        let input: Result<[UInt8], PassphraseInputError> = self.state.withLock { state in
            state.prompts.append(prompt)
            if state.inputs.isEmpty == true {
                return .failure(.unavailable("no scripted input"))
            }
            return state.inputs.removeFirst()
        }
        var bytes = try input.get()
        return Passphrase(consumingZeroing: &bytes)
    }
}
