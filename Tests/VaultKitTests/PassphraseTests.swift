import Foundation
import Testing
import VaultKit

@Suite struct PassphraseTests {
    private struct BodyError: Error, Equatable {}

    @Test func dataInitializerZeroesItsSource() {
        var data = Data("correct horse".utf8)
        let passphrase = Passphrase(consumingZeroing: &data)
        let bytes = passphrase.withBytes { Array($0) }
        #expect(data == Data(repeating: 0, count: 13))
        #expect(bytes == Array("correct horse".utf8))
    }

    @Test func byteArrayInitializerZeroesItsSource() {
        var source = Array("battery staple".utf8)
        let passphrase = Passphrase(consumingZeroing: &source)
        let bytes = passphrase.withBytes { Array($0) }
        #expect(source == [UInt8](repeating: 0, count: 14))
        #expect(bytes == Array("battery staple".utf8))
    }

    @Test func countIsTheLengthInBytes() {
        var data = Data("pässword".utf8)
        let passphrase = Passphrase(consumingZeroing: &data)
        let count = passphrase.count
        #expect(count == 9)
    }

    @Test func emptyPassphraseHasNoBytes() {
        var data = Data()
        let passphrase = Passphrase(consumingZeroing: &data)
        let count = passphrase.count
        let bytes = passphrase.withBytes { Array($0) }
        #expect(count == 0)
        #expect(bytes.isEmpty == true)
    }

    @Test func withBytesRethrowsTheBodysError() {
        var data = Data("secret".utf8)
        let passphrase = Passphrase(consumingZeroing: &data)
        #expect(throws: BodyError()) {
            try passphrase.withBytes { _ in throw BodyError() }
        }
    }

    @Test func equalBytesMatch() {
        var first = Data("same".utf8)
        var second = Array("same".utf8)
        let left = Passphrase(consumingZeroing: &first)
        let right = Passphrase(consumingZeroing: &second)
        let result = left.matches(right)
        #expect(result == true)
    }

    @Test func differentBytesDoNotMatch() {
        var first = Data("same".utf8)
        var second = Data("sane".utf8)
        let left = Passphrase(consumingZeroing: &first)
        let right = Passphrase(consumingZeroing: &second)
        let result = left.matches(right)
        #expect(result == false)
    }

    @Test func differentLengthsDoNotMatch() {
        var first = Data("same".utf8)
        var second = Data("samey".utf8)
        let left = Passphrase(consumingZeroing: &first)
        let right = Passphrase(consumingZeroing: &second)
        let result = left.matches(right)
        #expect(result == false)
    }
}
