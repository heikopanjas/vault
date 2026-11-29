import Testing
import VaultKit

@Suite struct ConfigurationErrorTests {
    @Test func lineErrorsNameTheLine() {
        let error = ConfigurationError(line: 3, message: "timeout must be an integer from 1 to 1440")
        #expect(error.description == "vault.conf line 3: timeout must be an integer from 1 to 1440")
    }

    @Test func fileLevelErrorsNameOnlyTheFile() {
        let error = ConfigurationError(line: nil, message: "/tmp/vault.conf is not valid UTF-8")
        #expect(error.description == "vault.conf: /tmp/vault.conf is not valid UTF-8")
    }
}
