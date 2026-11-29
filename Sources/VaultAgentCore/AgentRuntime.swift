import Darwin
import Foundation
import VaultKit
import VaultSystem

/// Starts the agent: logs, adopts a mounted vault, and forwards every event source into the service (spec 7.1).
public struct AgentRuntime: Sendable {
    /// The event sources the agent listens to.
    public struct Sources: Sendable {
        public var disk: any DiskArbitrating
        public var power: any PowerEventSource
        public var screenLock: any EventSource
        public var stop: any EventSource

        public init(disk: any DiskArbitrating, power: any PowerEventSource, screenLock: any EventSource, stop: any EventSource) {
            self.disk = disk
            self.power = power
            self.screenLock = screenLock
            self.stop = stop
        }
    }

    public let serviceName: String
    private let service: VaultService
    private let sources: Sources
    private let log: any VaultLogging
    private let powerRegistered: Bool

    /// `powerRegistered` tells whether the power source could register with IOKit; a failure is logged at start.
    public init(service: VaultService, sources: Sources, log: any VaultLogging, serviceName: String, powerRegistered: Bool = true) {
        self.service = service
        self.sources = sources
        self.log = log
        self.serviceName = serviceName
        self.powerRegistered = powerRegistered
    }

    /// The runtime over the real adapters. Tests pass another stop signal and a unique screen-lock name.
    public static func live(environment: [String: String], allowTestKeys: Bool, stopSignal: Int32 = SIGTERM, screenLockName: String = "com.apple.screenIsLocked") -> AgentRuntime {
        let log = SystemLog(category: "agent")
        let runner = SystemProcessRunner()
        let clock = SystemClock()
        let disk = SystemDiskArbitration()
        let power = SystemPowerEvents()
        let service = VaultService(
            environment: environment,
            allowTestKeys: allowTestKeys,
            images: HdiutilDiskImages(runner: runner),
            detacher: Detacher(arbitrator: disk, inspector: SystemProcessInspector(), clock: clock),
            fileSystem: SystemFileSystem(),
            clock: clock,
            notifier: Notifier(runner: runner, log: log),
            log: log
        )
        let sources = Sources(disk: disk, power: power, screenLock: SystemScreenLockEvents(notificationName: screenLockName), stop: SystemSignalEvents(signal: stopSignal))
        return AgentRuntime(service: service, sources: sources, log: log, serviceName: AgentProtocol.serviceName(environment: environment), powerRegistered: power.isRegistered)
    }

    /// Logs the start, adopts a mounted vault, starts one task per event source and returns the request handler.
    /// The stop source makes the service close the vault, then calls `onStop(0)`.
    public func start(onStop: @escaping @Sendable (Int32) -> Void) async -> AgentRequestHandler {
        self.log.notice("vault-agent \(VaultKitInfo.version) started, pid \(ProcessInfo.processInfo.processIdentifier), service \(self.serviceName)")
        if self.powerRegistered == false {
            self.log.error("cannot register for power notifications; the vault will not close before sleep")
        }
        let service = self.service
        let sources = self.sources
        await service.adoptIfMounted()
        Task {
            for await event in sources.disk.events {
                await service.handle(Self.serviceEvent(for: event))
            }
        }
        Task {
            for await event in sources.power.events {
                await service.handle(Self.serviceEvent(for: event))
            }
        }
        Task {
            for await _ in sources.screenLock.events {
                await service.handle(.screenLocked)
            }
        }
        Task {
            for await _ in sources.stop.events {
                await service.stop()
                onStop(0)
                return
            }
        }
        return AgentRequestHandler(service: service)
    }

    /// Logs why the XPC listener could not start and returns the exit status 69.
    public func listenFailed(_ error: any Error) -> Int32 {
        self.log.error("cannot listen on \(self.serviceName): \(error)")
        return 69
    }

    private static func serviceEvent(for event: DiskEvent) -> ServiceEvent {
        switch event {
            case .volumeMounted(let bsdName):
                return .diskMounted(bsdName: bsdName)
            case .disappeared(let bsdName):
                return .diskDisappeared(bsdName: bsdName)
        }
    }

    private static func serviceEvent(for event: PowerEvent) -> ServiceEvent {
        switch event {
            case .willSleep(let acknowledgement):
                return .willSleep(acknowledgement)
            case .hasPoweredOn:
                return .hasPoweredOn
        }
    }
}
