import Foundation
import VaultKit

/// The agent's state: the open session, its auto-close policy and its timer (spec 7).
///
/// Every request and event runs through `serially`, one after another, so no two vault operations overlap even
/// across the suspension points inside them.
public actor VaultService {
    /// An open vault: the image and the configuration it was opened or adopted with, which it keeps until it closes.
    private struct Session: Sendable {
        let image: AttachedImage
        let mountPoint: URL
        let configuration: VaultConfiguration
        var policy: AutoClosePolicy
        var deadline: Date
    }

    private static let closeTimeout: Duration = .seconds(15)
    private static let sleepBudget: Duration = .seconds(20)

    private let environment: [String: String]
    private let allowTestKeys: Bool
    private let images: any DiskImages
    private let detacher: Detacher
    private let fileSystem: any FileSystem
    private let clock: any WallClock
    private let notifier: Notifier
    private let log: any VaultLogging

    private var session: Session?
    private var timer: Task<Void, Never>?
    private var lastOperation: Task<Void, Never>?

    public init(
        environment: [String: String],
        allowTestKeys: Bool,
        images: any DiskImages,
        detacher: Detacher,
        fileSystem: any FileSystem,
        clock: any WallClock,
        notifier: Notifier,
        log: any VaultLogging
    ) {
        self.environment = environment
        self.allowTestKeys = allowTestKeys
        self.images = images
        self.detacher = detacher
        self.fileSystem = fileSystem
        self.clock = clock
        self.notifier = notifier
        self.log = log
    }

    /// Closed, open, or closing after a busy automatic close, from the actor's state without touching the disk.
    public var status: VaultStatus {
        guard let session = self.session else {
            return .closed
        }
        if session.policy.retryAt != nil {
            return .closing(Self.vaultSession(session), holders: session.policy.holders)
        }
        return .open(Self.vaultSession(session))
    }

    // MARK: Entry points

    /// Handles one request. For `open`, `secret` holds the passphrase; this copy is zeroed whatever happens.
    public func handle(_ request: AgentRequest, secret: Data) async -> AgentReply {
        return await self.serially { await self.process(request, secret: secret) }
    }

    public func handle(_ event: ServiceEvent) async -> Void {
        let received = self.clock.now()
        await self.serially { await self.process(event, received: received) }
    }

    /// Adopts the configured image when it is mounted at agent start.
    public func adoptIfMounted() async -> Void {
        await self.serially { await self.adoptAtStart() }
    }

    /// Tries one detach with a 15 s limit, then returns, whatever the outcome (spec 7.5).
    public func stop() async -> Void {
        await self.serially { await self.shutDown() }
    }

    // MARK: Requests

    private func process(_ request: AgentRequest, secret: Data) async -> AgentReply {
        var copy = secret
        defer {
            copy.zeroBytes()
        }
        let configuration: VaultConfiguration
        do {
            configuration = try self.reloadConfiguration()
        }
        catch {
            return .failure(.invalidConfiguration(error.description))
        }
        if let minutes = request.timeoutMinutes {
            if VaultConfiguration.timeoutMinutesRange.contains(minutes) == false {
                return .failure(.internalError("timeout must be an integer from 1 to 1440"))
            }
        }
        switch request {
            case .open(let minutes):
                let timeout = Self.timeout(minutes: minutes, configuration: configuration)
                return await self.open(passphrase: Passphrase(consumingZeroing: &copy), configuration: configuration, timeout: timeout)
            case .extend(let minutes):
                return self.extend(timeout: Self.timeout(minutes: minutes, configuration: configuration))
            case .close:
                return await self.close()
            case .status:
                return .status(self.status)
        }
    }

    private func open(passphrase: consuming Passphrase, configuration: VaultConfiguration, timeout: Duration) async -> AgentReply {
        if self.session != nil {
            // Already open: the passphrase is dropped, and open acts as extend.
            return self.extend(timeout: timeout)
        }
        let vault = self.vault(with: configuration)
        let image: AttachedImage
        do {
            image = try await vault.attach(passphrase: passphrase)
        }
        catch {
            self.log.error("open failed: \(error)")
            return .failure(AgentFailure(error))
        }
        if let mountPoint = image.mountPoint {
            return .opened(self.begin(image: image, mountPoint: mountPoint, configuration: configuration, timeout: timeout, verb: "opened"))
        }
        try? await vault.detach(image, timeout: Self.closeTimeout)
        self.log.error("open failed: the vault was attached but not mounted")
        return .failure(.internalError("the vault was attached but not mounted"))
    }

    /// A fresh deadline from the requested or the current file's timeout. Also ends a busy retry: the vault is
    /// open again.
    private func extend(timeout: Duration) -> AgentReply {
        guard var session = self.session else {
            return .failure(.notOpen)
        }
        session.deadline = session.policy.start(now: self.clock.now(), timeout: timeout)
        self.session = session
        self.log.notice("extended, auto-close at \(Self.timestamp(session.deadline))")
        self.reschedule()
        return .opened(Self.vaultSession(session))
    }

    private func close() async -> AgentReply {
        guard let session = self.session else {
            return .closed
        }
        do {
            try await self.vault(with: session.configuration).detach(session.image, timeout: Self.closeTimeout)
        }
        catch {
            self.log.notice("close (request) failed: \(error)")
            return .failure(AgentFailure(error))
        }
        self.endSession(reason: "request")
        return .closed
    }

    // MARK: Events

    private func process(_ event: ServiceEvent, received: Date) async -> Void {
        switch event {
            case .diskMounted(let bsdName):
                await self.adopt(mountedVolume: bsdName)
            case .diskDisappeared(let bsdName):
                self.disappeared(bsdName)
            case .willSleep(let acknowledgement):
                await self.prepareForSleep(acknowledgement, budgetEnd: received.adding(Self.sleepBudget))
            case .hasPoweredOn:
                await self.wake()
            case .screenLocked:
                if let session = self.session {
                    await self.autoClose(session, trigger: .screenLock, timeout: Self.closeTimeout)
                }
        }
    }

    /// A volume that belongs to the configured image was mounted while closed: adopt it. While open or closing
    /// this is normally the agent's own attach, and is ignored.
    private func adopt(mountedVolume bsdName: String) async -> Void {
        if self.session == nil {
            if let (image, configuration) = await self.configuredImage() {
                if let mountPoint = image.mountPoint {
                    if image.volumeDisk == bsdName {
                        _ = self.begin(image: image, mountPoint: mountPoint, configuration: configuration, timeout: configuration.timeout, verb: "adopted")
                    }
                }
            }
        }
    }

    private func adoptAtStart() async -> Void {
        guard let (image, configuration) = await self.configuredImage() else {
            return
        }
        if let mountPoint = image.mountPoint {
            _ = self.begin(image: image, mountPoint: mountPoint, configuration: configuration, timeout: configuration.timeout, verb: "adopted")
        }
        else {
            self.log.notice("\(image.imagePath.path(percentEncoded: false)) is attached but not mounted; left alone")
        }
    }

    private func disappeared(_ bsdName: String) -> Void {
        if let session = self.session {
            if bsdName == session.image.wholeDisk || bsdName == session.image.volumeDisk {
                self.endSession(reason: "external")
            }
        }
    }

    /// Closes within the sleep budget, measured from when the event arrived, then lets the system sleep.
    private func prepareForSleep(_ acknowledgement: any PowerAcknowledging, budgetEnd: Date) async -> Void {
        if let session = self.session {
            let remaining = max(budgetEnd.timeIntervalSince(self.clock.now()), 0)
            await self.autoClose(session, trigger: .sleep, timeout: .seconds(remaining))
        }
        acknowledgement.allow()
    }

    /// After wake: a busy close is retried at once; an open vault is checked against its deadline.
    private func wake() async -> Void {
        if let session = self.session {
            if session.policy.retryAt != nil {
                await self.autoClose(session, trigger: .wake, timeout: Self.closeTimeout)
            }
            else {
                await self.tick()
            }
        }
    }

    private func shutDown() async -> Void {
        if let session = self.session {
            do {
                try await self.vault(with: session.configuration).detach(session.image, timeout: Self.closeTimeout)
                self.endSession(reason: "agentStop")
            }
            catch {
                self.log.error("close (agentStop) failed: \(error)")
            }
        }
    }

    // MARK: Timer

    /// Detaches when the policy says so; otherwise waits again.
    private func tick() async -> Void {
        if let session = self.session {
            if case .detach(let trigger) = session.policy.nextAction(now: self.clock.now()) {
                await self.autoClose(session, trigger: trigger, timeout: Self.closeTimeout)
            }
            else {
                self.reschedule()
            }
        }
    }

    /// Replaces the timer with one that wakes at the retry time or the deadline, at most 30 s from now.
    private func reschedule() -> Void {
        self.timer?.cancel()
        self.timer = nil
        if let session = self.session {
            let wake = min(session.policy.retryAt ?? session.deadline, self.clock.now().adding(AutoClosePolicy.maximumWait))
            let clock = self.clock
            self.timer = Task {
                do {
                    try await clock.sleep(until: wake)
                }
                catch {
                    return
                }
                await self.serially { await self.tick() }
            }
        }
    }

    // MARK: Closing

    /// An automatic close. On busy, a timeout or any other failure the vault keeps closing: it is retried, and
    /// the first failure of the session posts the busy notification.
    private func autoClose(_ session: Session, trigger: AutoClosePolicy.Trigger, timeout: Duration) async -> Void {
        do {
            try await self.vault(with: session.configuration).detach(session.image, timeout: timeout)
        }
        catch {
            await self.closeFailed(session, error: error, trigger: trigger)
            return
        }
        self.endSession(reason: trigger.rawValue)
    }

    private func closeFailed(_ session: Session, error: VaultError, trigger: AutoClosePolicy.Trigger) async -> Void {
        var holders: [HoldingProcess] = []
        if case .busy(let busyHolders) = error {
            holders = busyHolders
            self.log.notice("close (\(trigger.rawValue)) busy, in use by \(HoldingProcess.listing(holders)); retrying")
        }
        else if error == .timedOut {
            self.log.notice("close (\(trigger.rawValue)) timed out; retrying")
        }
        else {
            self.log.error("close (\(trigger.rawValue)) failed: \(error); retrying")
        }
        var session = session
        let isFirst = session.policy.busy(now: self.clock.now(), holders: holders, retryInterval: session.configuration.busyRetryInterval)
        self.session = session
        self.reschedule()
        if isFirst == true {
            await self.notifier.post(message: Notifier.busyMessage(holders: holders))
        }
    }

    private func endSession(reason: String) -> Void {
        self.session = nil
        self.timer?.cancel()
        self.timer = nil
        self.log.notice("closed (\(reason))")
    }

    // MARK: Helpers

    /// Starts a session for an attached, mounted image and returns its reply.
    private func begin(image: AttachedImage, mountPoint: URL, configuration: VaultConfiguration, timeout: Duration, verb: String) -> VaultSession {
        var policy = AutoClosePolicy()
        let deadline = policy.start(now: self.clock.now(), timeout: timeout)
        let session = Session(image: image, mountPoint: mountPoint, configuration: configuration, policy: policy, deadline: deadline)
        self.session = session
        self.log.notice("\(verb) \(mountPoint.path(percentEncoded: false)), auto-close at \(Self.timestamp(deadline))")
        self.reschedule()
        return Self.vaultSession(session)
    }

    /// The configured image if it is attached, with the configuration it was found with.
    private func configuredImage() async -> (AttachedImage, VaultConfiguration)? {
        let configuration: VaultConfiguration
        do {
            configuration = try self.reloadConfiguration()
        }
        catch {
            return nil
        }
        do {
            if let image = try await self.vault(with: configuration).attachedImage() {
                return (image, configuration)
            }
        }
        catch {
            self.log.error("cannot list attached images: \(error)")
        }
        return nil
    }

    private func reloadConfiguration() throws(ConfigurationError) -> VaultConfiguration {
        do {
            return try VaultConfiguration.load(environment: self.environment, fileSystem: self.fileSystem, allowTestKeys: self.allowTestKeys)
        }
        catch {
            self.log.error("invalid configuration: \(error.description)")
            throw error
        }
    }

    private func vault(with configuration: VaultConfiguration) -> Vault {
        return Vault(configuration: configuration, images: self.images, detacher: self.detacher, fileSystem: self.fileSystem)
    }

    /// Runs `operation` after every operation started before it has finished.
    private func serially<T: Sendable>(_ operation: @escaping @Sendable () async -> T) async -> T {
        let previous = self.lastOperation
        let task = Task {
            await previous?.value
            return await operation()
        }
        self.lastOperation = Task {
            _ = await task.value
        }
        return await task.value
    }

    /// The requested session length, or the configured timeout when the request asks for none.
    private static func timeout(minutes: Int?, configuration: VaultConfiguration) -> Duration {
        return minutes.map { .seconds($0 * 60) } ?? configuration.timeout
    }

    private static func vaultSession(_ session: Session) -> VaultSession {
        return VaultSession(imagePath: session.image.imagePath.path(percentEncoded: false), mountPoint: session.mountPoint.path(percentEncoded: false), deadline: session.deadline)
    }

    private static func timestamp(_ date: Date) -> String {
        return date.formatted(.iso8601)
    }
}
