import Testing
import VaultSystem

@Suite struct SystemLogTests {
    @Test func bothLevelsCanBeLogged() {
        let log = SystemLog(category: "test")
        log.notice("vault system test notice")
        log.error("vault system test error")
    }
}
