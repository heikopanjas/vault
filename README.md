# vault

vault keeps certificates and private keys in an encrypted APFS sparse bundle that is mounted only while you use it. A small login agent, `vault-agent`, closes the vault after a timeout, before the Mac sleeps, when the screen locks, and when you log out.

You type the passphrase each time you open the vault, ideally pasted from your password manager. vault never stores it: not in the Keychain, not in a file, not in a log.

## Requirements

- macOS 14 or later, on Apple Silicon or Intel
- The Swift 6.4 toolchain, for building
- `~/.local/bin` on your `PATH`, or another install prefix (see below)

## Install

```sh
./build.sh install
```

This builds release binaries, copies `vault` and `vault-agent` to `~/.local/bin`, writes `~/Library/LaunchAgents/com.panjas.vault-agent.plist` and loads the agent. The agent then starts at every login. To install somewhere else, set `PREFIX`; the binaries go to `$PREFIX/bin`. For example, `PREFIX=/opt/vault ./build.sh install` installs to `/opt/vault/bin`.

On the first install macOS shows a "Background Items Added" notice. The agent appears in System Settings under General, Login Items & Extensions.

Running `install` again replaces an installed version. It stops the old agent first, and that closes an open vault.

## Uninstall

```sh
./build.sh uninstall
```

This stops the agent, which closes an open vault, and removes the two binaries and the plist. Your vault image and `~/.config/vault` stay where they are.

## Usage

Create the vault once, giving it a name and the image path:

```sh
vault init Vault --image ~/Vault.sparsebundle
```

`init` asks for a new passphrase twice and creates the image, a 1 GB sparse bundle encrypted with AES-256. The name is also the volume name Finder shows. It then turns off Spotlight indexing on the new volume with `sudo mdutil`, so it may ask for your macOS password. If that step fails, `init` prints the command to run yourself and carries on. `init` refuses to overwrite an existing image.

`init` can also choose where the vault is mounted and how long sessions last:

```sh
vault init Work --image ~/Keys/Work.sparsebundle --mount ~/Work --timeout 30
```

The image path must end in `.sparsebundle`. Both paths may be relative to the current directory. `--mount` sets the mount point; vault creates the directory if needed. Without a mount point, macOS mounts the vault at `/Volumes/<name>`. The name may not contain `/` or `:`. `init` writes the name, the image path and, if given, the mount point and the timeout into `vault.conf`, so `vault open` and the agent use them from then on. It changes only those lines and keeps the rest of the file.

Open the vault and change into it:

```sh
cd "$(vault open)"
```

`open` prints the mount point and nothing else, which is what makes the `cd` work. When the vault is closed, it asks for the passphrase. When the vault is already open, it skips the prompt and restarts the timeout instead, so running `vault open` again buys you another 15 minutes.

`--timeout` sets the length of this one session in minutes, without changing `vault.conf`:

```sh
vault open --timeout 5
```

Close it before the timeout:

```sh
vault close
```

If a process still has a file open in the vault, `close` refuses and lists it, for example:

```
vault: the vault is in use by:
  812 Terminal
```

Quit or `cd` out of that process and run `vault close` again.

Check the state:

```sh
vault status
```

The output is one of these lines:

```
closed
open at /Volumes/Vault — auto-close in 12 min
open at /Volumes/Vault — closing, in use by Terminal (812), ssh (901)
open at /Volumes/Vault — closing, retrying
```

`open`, `close` and `status` also take the vault's name, for example `vault open Work`. Without it they mean the configured vault. With a name that is not the configured one, they stop with `no vault named …`. vault manages one vault for now; the names are there so that a later version can handle several.

`vault --help` lists the commands, `vault help init` or `vault init --help` explains one, and `vault --version` prints the version.

When stdin is not a terminal, `vault` reads the passphrase as one line from stdin, so scripts can pipe it in. Keep it out of your shell history if you do.

### Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Success |
| 1 | The operation failed, for example a wrong passphrase or a busy vault |
| 64 | Unknown command or extra arguments |
| 69 | `vault-agent` is not reachable; check `launchctl print gui/$(id -u)/com.panjas.vault-agent` or run `./build.sh install` |
| 78 | `vault.conf` is invalid; the message names the line |

## Configuration

Settings live in `~/.config/vault/vault.conf`. The file is optional; without it every setting has its default. The `VAULT_CONFIG` environment variable points vault at another file. Only `vault init` writes it: the `name` and `image` lines, and `mount` and `timeout` when you gave them.

```
# ~/.config/vault/vault.conf
image = ~/Keys/Vault.sparsebundle
mount = ~/Vault
timeout = 20
```

| Key | Default | Meaning |
| --- | --- | --- |
| `name` | `Vault` | The vault's name and volume name, which `open`, `close` and `status` accept. Not empty, without `/` or `:` |
| `image` | `~/Vault.sparsebundle` | The vault image. An absolute path or one starting with `~/`, ending in `.sparsebundle` |
| `mount` | not set | Where to mount the vault. Without it macOS picks the place, normally `/Volumes/` followed by the name. vault creates the directory if needed |
| `timeout` | `15` | Minutes until the vault closes on its own, from 1 to 1440. `vault open --timeout` overrides it for one session |
| `test_timeout_seconds` | not set | Debug builds only: replaces `timeout` with a number of seconds, for the tests |
| `test_retry_seconds` | not set | Debug builds only: replaces the 60 s wait between busy retries, for the tests |

Each line is `key = value`. Lines starting with `#` are comments. Values are taken literally, without quotes or escapes. The agent reads the file again for every request, so edits apply without a restart. An open vault keeps the image and timeout it was opened with until it closes; `vault open` on an open vault uses the timeout in the file as it is now.

## When the vault closes on its own

- When the timeout runs out. The countdown restarts with every `vault open`.
- Before the Mac sleeps. The agent gets up to 20 seconds, then lets the Mac sleep either way.
- When the screen locks.
- When the agent stops: at logout, shutdown, `./build.sh uninstall` or a reinstall.

If a process has a file open in the vault at that moment, the vault stays open, `vault status` shows `closing`, and the agent tries again every 60 seconds and right after the Mac wakes. You get one notification per session for this.

The first notification may make macOS ask whether Script Editor may send notifications. vault posts them through `osascript`, which macOS counts as Script Editor. Allow it in System Settings under Notifications, Script Editor, or you will not see the busy warning.

If you mount the image yourself, for example with `hdiutil attach`, the agent notices and applies the same timeout. If you detach it yourself, the agent notices that too.

## Backing up, resizing and changing the passphrase

Do all three while the vault is closed.

The sparse bundle is a directory. Copy it as a whole to back it up:

```sh
vault close
ditto ~/Vault.sparsebundle /Volumes/Backup/Vault.sparsebundle
```

The image takes only the space its contents need, up to its maximum size, 1 GB at first. To raise the limit, for example to 2 GB:

```sh
hdiutil resize -size 2g ~/Vault.sparsebundle
```

To change the passphrase:

```sh
hdiutil chpass ~/Vault.sparsebundle
```

## The agent

The agent logs to the unified log under the subsystem `com.panjas.vault`. Watch it live:

```sh
log stream --predicate 'subsystem == "com.panjas.vault"'
```

`log show --last 1h --predicate 'subsystem == "com.panjas.vault"'` shows the past hour.

Restart the agent, for example after editing its plist:

```sh
launchctl kickstart -k gui/$(id -u)/com.panjas.vault-agent
```

A restart closes an open vault first.

## Development

All tasks go through `build.sh`; `./build.sh help` lists them. `./build.sh test` runs every test with code coverage and fails unless the four libraries are covered to 100% of regions, functions and lines. The integration tests run the built binaries under a throwaway launch agent, so they need a logged-in session. They never touch your vault, your configuration or the installed agent.

`docs/SPECIFICATION.md` is the binding specification, `docs/IMPLEMENTATION_PLAN.md` tracks the work, and `UPDATES.md` records every decision.

## License

MIT, see [LICENSE](LICENSE).
