import ArgumentParser
import Foundation
import VaultKit

/// `vault init`: creates the encrypted image locally, without the agent, and records a given image path and
/// timeout in `vault.conf` (spec 8.2).
struct InitCommand: ParsableCommand, VaultSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: "Create the encrypted vault image.",
        discussion: "IMAGE, --mount and --timeout are written to vault.conf, so that vault open and the agent use them. Other lines of vault.conf stay as they are."
    )

    private static let detachTimeout: Duration = .seconds(15)
    private static let sudo = URL(filePath: "/usr/bin/sudo")

    @Argument(help: "The image to create, ending in .sparsebundle. Without it, the image named in vault.conf, else ~/Vault.sparsebundle.")
    var image: String?

    @Option(help: "Where to mount the vault, written to vault.conf. Without it, the mount in vault.conf, else macOS chooses /Volumes/<name>.")
    var mount: String?

    @Option(help: "The volume name, shown in Finder and used for the mount point when no mount is set.")
    var name: String = Vault.defaultVolumeName

    @Option(help: "Minutes until the vault closes on its own, from 1 to 1440, written to vault.conf.")
    var timeout: Int?

    func validate() throws -> Void {
        if let image = self.image {
            if image.hasSuffix(".sparsebundle") == false {
                throw ValidationError("IMAGE must end in .sparsebundle")
            }
            if image.contains("\n") == true {
                throw ValidationError("IMAGE must not contain a line break")
            }
        }
        if let mount = self.mount {
            if mount.isEmpty == true {
                throw ValidationError("--mount must not be empty")
            }
            if mount.contains("\n") == true {
                throw ValidationError("--mount must not contain a line break")
            }
        }
        if self.name.isEmpty == true {
            throw ValidationError("--name must not be empty")
        }
        if self.name.contains("/") == true {
            throw ValidationError("--name must not contain / or :")
        }
        if self.name.contains(":") == true {
            throw ValidationError("--name must not contain / or :")
        }
        if let timeout = self.timeout {
            if VaultConfiguration.timeoutMinutesRange.contains(timeout) == false {
                throw ValidationError("--timeout must be an integer from 1 to 1440")
            }
        }
    }

    func execute(in context: CLIContext) async -> Int32 {
        context.setUmask(0o077)
        let home = context.fileSystem.homeDirectory
        let text: String
        var configuration: VaultConfiguration
        do {
            text = try VaultConfiguration.loadText(environment: context.environment, fileSystem: context.fileSystem)
            configuration = try VaultConfiguration.parse(text, home: home, allowTestKeys: context.allowTestKeys)
        }
        catch {
            return CLIReport.configuration(error, context: context)
        }
        // The settings given on the command line, written to vault.conf once the image exists.
        var settings: [(key: String, value: String)] = []
        if let image = self.image {
            configuration.imageURL = Self.absoluteURL(image, home: home, currentDirectory: context.currentDirectory)
            settings.append((key: "image", value: configuration.imageURL.path(percentEncoded: false)))
        }
        if let mount = self.mount {
            let mountPoint = Self.absoluteURL(mount, home: home, currentDirectory: context.currentDirectory)
            configuration.mountPoint = mountPoint
            settings.append((key: "mount", value: mountPoint.path(percentEncoded: false)))
        }
        if let timeout = self.timeout {
            settings.append((key: "timeout", value: String(timeout)))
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
            try await vault.create(volumeName: self.name, passphrase: passphrase)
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
        return Self.writeConfiguration(text, settings: settings, context: context)
    }

    /// Records the settings given on the command line in `vault.conf`.
    private static func writeConfiguration(_ text: String, settings: [(key: String, value: String)], context: CLIContext) -> Int32 {
        if settings.isEmpty == true {
            return 0
        }
        let url = VaultConfiguration.fileURL(environment: context.environment, home: context.fileSystem.homeDirectory)
        let path = url.path(percentEncoded: false)
        do {
            try context.fileSystem.writeFile(Data(VaultConfiguration.updatedText(text, setting: settings).utf8), to: url)
        }
        catch {
            return CLIReport.error("the image was created, but \(path) could not be written: \(error.message)", context: context)
        }
        context.stdout("wrote \(path)\n")
        return 0
    }

    /// A command-line path made absolute: `~/` is the home directory, a relative path starts at the working directory.
    private static func absoluteURL(_ path: String, home: URL, currentDirectory: URL) -> URL {
        if path.hasPrefix("~/") == true {
            return home.appending(path: String(path.dropFirst(2))).standardizedFileURL
        }
        if path.hasPrefix("/") == true {
            return URL(filePath: path).standardizedFileURL
        }
        return currentDirectory.appending(path: path).standardizedFileURL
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
