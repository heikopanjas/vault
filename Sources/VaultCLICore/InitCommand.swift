import ArgumentParser
import Foundation
import VaultKit

/// `vault init`: creates the encrypted image locally, without the agent (spec 8.2).
struct InitCommand: ParsableCommand, VaultSubcommand {
    static let configuration = CommandConfiguration(commandName: "init", abstract: "Create the encrypted vault image.")

    private static let detachTimeout: Duration = .seconds(15)
    private static let sudo = URL(filePath: "/usr/bin/sudo")

    func execute(in context: CLIContext) async -> Int32 {
        context.setUmask(0o077)
        let configuration: VaultConfiguration
        do {
            configuration = try VaultConfiguration.load(environment: context.environment, fileSystem: context.fileSystem, allowTestKeys: context.allowTestKeys)
        }
        catch {
            return CLIReport.configuration(error, context: context)
        }
        let detacher = Detacher(arbitrator: context.arbitrator, inspector: context.inspector, clock: context.clock)
        let vault = Vault(configuration: configuration, images: HdiutilDiskImages(runner: context.runner), detacher: detacher, fileSystem: context.fileSystem)
        let imagePath = configuration.imageURL.path(percentEncoded: false)
        if vault.imageExists() == true {
            return CLIReport.error("\(imagePath) already exists", context: context)
        }
        let passphrase: Passphrase
        do {
            passphrase = try context.passphraseReader.readPassphrase(prompt: "New passphrase: ")
        }
        catch {
            return CLIReport.input(error, context: context)
        }
        let repeated: Passphrase
        do {
            repeated = try context.passphraseReader.readPassphrase(prompt: "Repeat passphrase: ")
        }
        catch {
            return CLIReport.input(error, context: context)
        }
        if passphrase.matches(repeated) == false {
            return CLIReport.error("passphrases do not match", context: context)
        }
        let image: AttachedImage
        do {
            try await vault.create(passphrase: passphrase)
            image = try await vault.attach(passphrase: passphrase)
        }
        catch {
            return CLIReport.failure(AgentFailure(error), context: context)
        }
        do {
            try vault.restrictMountPoint(image)
        }
        catch {
            try? await vault.detach(image, timeout: Self.detachTimeout)
            return CLIReport.failure(AgentFailure(error), context: context)
        }
        await Self.disableSpotlight(on: image, context: context)
        do {
            try await vault.detach(image, timeout: Self.detachTimeout)
        }
        catch {
            return CLIReport.failure(AgentFailure(error), context: context)
        }
        context.stdout("created \(imagePath)\n")
        return 0
    }

    /// Runs `sudo mdutil -i off <mount>`, with `-n` when stdin is not a terminal; a failure only prints a hint.
    private static func disableSpotlight(on image: AttachedImage, context: CLIContext) async -> Void {
        guard let mountURL = image.mountPoint else {
            return
        }
        let mountPoint = mountURL.path(percentEncoded: false)
        var arguments = ["/usr/bin/mdutil", "-i", "off", mountPoint]
        if context.isInteractive == false {
            arguments.insert("-n", at: 0)
        }
        let status = (try? await context.runner.run(Self.sudo, arguments: arguments, timeout: .seconds(60)))?.status
        if status != 0 {
            context.stderr("vault: could not turn off Spotlight indexing; run: sudo mdutil -i off \"\(mountPoint)\"\n")
        }
    }
}
