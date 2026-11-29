import Foundation
import Testing
import VaultKit

@Suite struct ProcessResultTests {
    @Test func keepsStatusAndOutput() {
        let result = ProcessResult(status: 1, stdout: Data("out".utf8), stderr: Data("err".utf8))
        #expect(result.status == 1)
        #expect(result.stdout == Data("out".utf8))
        #expect(result.stderr == Data("err".utf8))
    }
}
