import Foundation
import TestSupport
import Testing
import VaultKit

@Suite struct NotifierTests {
    @Test func argumentsKeepTheMessageOutOfTheScript() {
        let message = #"in use by "quoted" \ back"#
        let arguments = Notifier.arguments(title: "vault", message: message)
        #expect(arguments == ["-e", "on run argv", "-e", "display notification (item 2 of argv) with title (item 1 of argv)", "-e", "end run", "vault", message])
        #expect(arguments.last == message)
        #expect(arguments.dropLast(2).contains { $0.contains("quoted") } == false)
    }

    @Test func busyMessageWithHolders() {
        let holders = [HoldingProcess(pid: 812, name: "Terminal"), HoldingProcess(pid: 901, name: "ssh")]
        #expect(Notifier.busyMessage(holders: holders) == "Could not close the vault: in use by Terminal (812), ssh (901). Retrying until it is free.")
    }

    @Test func busyMessageWithoutHolders() {
        #expect(Notifier.busyMessage(holders: []) == "Could not close the vault. Retrying until it is free.")
    }

    @Test func postRunsOsascriptWithAFiveSecondTimeout() async {
        let runner = FakeProcessRunner()
        let log = RecordingLog()
        runner.enqueue(status: 0)
        await Notifier(runner: runner, log: log).post(message: "hello")
        let expected = FakeProcessRunner.Call(
            executable: URL(filePath: "/usr/bin/osascript"),
            arguments: Notifier.arguments(title: "vault", message: "hello"),
            passphrase: nil,
            timeout: .seconds(5)
        )
        #expect(runner.calls == [expected])
        #expect(log.entries.isEmpty == true)
    }

    @Test func nonZeroExitIsLogged() async {
        let runner = FakeProcessRunner()
        let log = RecordingLog()
        runner.enqueue(status: 1, stderr: "execution error")
        await Notifier(runner: runner, log: log, osascript: URL(filePath: "/usr/bin/osascript")).post(message: "hello")
        #expect(log.errors == ["notification failed: osascript exited with status 1"])
    }

    @Test func launchFailureIsLogged() async {
        let runner = FakeProcessRunner()
        let log = RecordingLog()
        runner.enqueue(.failure(.launchFailed("no such file")))
        await Notifier(runner: runner, log: log).post(message: "hello")
        #expect(log.errors == ["notification failed: no such file"])
    }

    @Test func timeoutIsLogged() async {
        let runner = FakeProcessRunner()
        let log = RecordingLog()
        runner.enqueue(.failure(.timedOut))
        await Notifier(runner: runner, log: log).post(message: "hello")
        #expect(log.errors == ["notification failed: osascript timed out"])
    }
}
