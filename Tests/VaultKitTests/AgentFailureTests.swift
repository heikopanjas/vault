import Testing
import VaultKit

@Suite struct AgentFailureTests {
    @Test(arguments: [
        (VaultError.imageExists(path: "/v.sparsebundle"), AgentFailure.internalError("/v.sparsebundle already exists")),
        (.notFound(path: "/v.sparsebundle"), .notFound(path: "/v.sparsebundle")),
        (.wrongPassphrase, .wrongPassphrase),
        (.busy([HoldingProcess(pid: 812, name: "Terminal")]), .busy([HoldingProcess(pid: 812, name: "Terminal")])),
        (.timedOut, .timedOut),
        (.hdiutilFailed(status: 1, message: "attach failed"), .hdiutilFailed("attach failed")),
        (.diskArbitration(status: 42), .diskArbitration(42)),
        (.io("Permission denied"), .internalError("Permission denied"))
    ])
    func vaultErrorsMapCaseByCase(error: VaultError, failure: AgentFailure) {
        #expect(AgentFailure(error) == failure)
    }
}
