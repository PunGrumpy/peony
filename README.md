<p align="center"><img src="apps/macos/Design/AppIcon-1024.png" width="128" alt=""></p>

<h1 align="center">Peony</h1>

<p align="center">One VPN at a time, from the menu bar.</p>

<p align="center"><img src="apps/macos/Design/snapshots/panel-live-light.png" width="340" alt="Peony's panel, connected to a VPN, with reachable hosts listed"></p>

Peony switches between your VPNs and keeps only one on, so their routes and DNS never fight. Once a tunnel is up, it checks the hosts you care about, so "connected" means you can reach them.

It works with FortiGate, AnyConnect, GlobalProtect, Pulse, F5, OpenVPN, WireGuard, NetBird and Tailscale.

## Install

```sh
brew install --cask pungrumpy/tap/peony
```

Peony isn't notarized yet. The first time you open it, go to **System Settings › Privacy & Security** and click **Open Anyway**.

Peony drives the open-source clients, so install the ones your VPNs need:

| VPN | Client |
| --- | --- |
| FortiGate SSL-VPN | `brew install openfortivpn` |
| AnyConnect, GlobalProtect, Pulse, F5, Array | `brew install openconnect` |
| OpenVPN | `brew install openvpn` |
| WireGuard | `brew install wireguard-tools` |
| Tailscale | `brew install --cask tailscale-app` or [Tailscale's Mac app](https://tailscale.com/download/mac) |
| NetBird | [NetBird's installer](https://docs.netbird.io/how-to/installation) |

## Use

1. Click the flower in the menu bar, then **Add VPN**.
2. Pick the kind, fill in what your admin gave you, and list a few hosts to check.
3. Click a route, or press <kbd>⌘1</kbd>–<kbd>⌘9</kbd>. Peony turns any other VPN off first.

To switch without opening the panel, turn on **Switch from anywhere** in Settings › General. Then <kbd>⌃⌥⌘1</kbd>–<kbd>⌃⌥⌘9</kbd> connects a route from any app and <kbd>⌃⌥⌘0</kbd> turns the VPN off. It's off by default, because a stray press can drop a VPN that signs in through a browser.

The first connection asks for an admin password once, to install the helper. A FortiGate that signs in with single sign-on, such as Microsoft Entra, works too: choose **Browser (SSO)** and Peony opens the sign-in page in its own window.

## Drive Peony from scripts and agents

The cask puts `peony` on your `PATH`. Without Homebrew, run `/Applications/Peony.app/Contents/Helpers/peony`.

```sh
peony list                 # your VPNs, and which one is active
peony status               # the tunnel: state, address, failure and its fix, host checks
peony connect <name|id>    # turns any other VPN off, connects, waits until it's on or failed
peony disconnect           # turns the active VPN off and waits until it's off
```

Add `--json` for one JSON object on stdout, the same shape for every command, and `--timeout <seconds>` to change how long `connect` (90 by default) or `disconnect` (30) waits. A name matches exactly, ignoring case; use the id when two VPNs share one. `connect` is done once the VPN is on and each host has been checked:

```json
{
  "outcome": "done",
  "tunnel": {
    "address": "10.212.134.5",
    "hosts": [
      { "host": "git.example.com", "ms": 23, "status": "reachable" },
      { "host": "wiki.example.com", "status": "unreachable" }
    ],
    "since": "2026-10-29T09:12:03Z",
    "state": "on",
    "timing": { "checksMs": 200, "readyMs": 2400, "teardownMs": 300, "tunnelMs": 1900 },
    "vpn": { "id": "6F1C0E52-0B7D-4C1A-9E43-2B1D8A6E7F10", "name": "Office" }
  },
  "version": 1,
  "vpns": [
    { "active": true, "endpoint": "vpn.example.com", "hosts": ["git.example.com", "wiki.example.com"],
      "id": "6F1C0E52-0B7D-4C1A-9E43-2B1D8A6E7F10", "kind": "forti", "name": "Office" }
  ]
}
```

`tunnel.timing` says how long the switch took. `readyMs` is the click to every host checked once: the old tunnel coming down (`teardownMs`), the new one coming up (`tunnelMs`) and the first host checks (`checksMs`). A FortiGate browser sign-in is a person's time, so `signInMs` reports it separately and `readyMs` leaves it out. A sign-in NetBird asks for happens outside Peony, so it counts as `tunnelMs`. `timing` is absent on a tunnel Peony adopted, and until every host has been checked once. Peony's panel shows it as `Ready in 2.4 s`, and its log window and the unified log (`log show --predicate 'subsystem == "app.peony"'`) record it.

| Exit | Meaning |
| --- | --- |
| 0 | Done: connected, disconnected, or status answered |
| 1 | The VPN failed. `.tunnel.failure` says why, and `.fix.command` holds an install command when one would fix it |
| 2 | Usage error |
| 3 | Peony isn't available: not running (for `list` and `status`), running but not answering, didn't open, a different version, or a sandbox blocked the socket |
| 4 | No VPN by that name, or more than one |
| 5 | Timed out while the tunnel was still changing. `.tunnel.signingIn` is true when a browser sign-in is waiting on you |
| 6 | Interrupted: someone else connected or disconnected, or the sign-in window was closed |

`list` and `status` never open Peony. `connect` and `disconnect` open it if it isn't running. `peony` talks to the app over a socket only your account can use, at `~/Library/Application Support/Peony/control.sock`, and the app stays the only thing that starts or stops a tunnel. Passwords, certificate trust, the helper, the log and editing VPNs stay in Peony's window.

### Use Peony from an AI agent

`peony mcp` is a [Model Context Protocol](https://modelcontextprotocol.io) server, so an agent lists Peony's tools next to its own instead of running shell commands. Add it once:

```sh
claude mcp add --scope user peony -- peony mcp    # Claude Code
codex mcp add peony -- peony mcp                  # Codex
```

For Cursor, add this to `~/.cursor/mcp.json`:

```json
{ "mcpServers": { "peony": { "command": "/Applications/Peony.app/Contents/Helpers/peony", "args": ["mcp"] } } }
```

Use the full path wherever the agent doesn't start with your shell's `PATH`. The tools are `list_vpns`, `vpn_status`, `connect_vpn` and `disconnect_vpn`. They take the same arguments as the commands above and return the same JSON, with `isError` set whenever the command would exit non-zero. `vpn_status` and `list_vpns` never open Peony; `connect_vpn` and `disconnect_vpn` do.

## How it works, and what runs as root

Setting routes and DNS needs root. Peony installs a small helper and a sudoers rule that lets your account run it without a password. The helper:

- takes one JSON request on stdin, never secrets in arguments;
- validates every field, rejecting line breaks, option-like values, WireGuard `PostUp`/`PreDown` hooks, and any OpenVPN option that runs a script, loads a plugin or opens a file;
- only executes clients from Homebrew's `bin` and `sbin` directories;
- writes configs to a root-only directory, and deletes FortiGate's and OpenVPN's as soon as they have been read. OpenVPN's password file stays until the tunnel closes, because OpenVPN reads it again to renegotiate and reconnect.

Passwords and WireGuard and OpenVPN configs live in your Keychain. Remove everything with `brew uninstall --zap peony`.

## Develop

You need [Bun](https://bun.sh), at the version in `package.json`, and the Command Line Tools with Swift 6.2 or later. Xcode isn't required. `bun run e2e` also needs `jq`: `brew install jq`.

```sh
bun install
bun run dev           # the app and the site (localhost:3000)
bun run test          # core tests
bun run e2e           # a real connect and switch, with stand-in VPN clients
bun run build         # Peony.app and the site
bun run package       # .dmg, .zip, checksums and the Homebrew cask
bun run install-app   # build, copy to /Applications, relaunch
bun run snapshots     # re-render every panel state
bun run contrast      # check the text colours' contrast, light and dark
bun run icon          # regenerate the app icon
```

Add `--filter=@peony/macos` or `--filter=web` to run a task for one of them.

The debug app keeps its own VPN list in a throwaway home (`/tmp/peony-dev-<uid>`, or `$PEONY_DEV_HOME`), so it runs beside the installed Peony and never stops it. Connecting or disconnecting from the debug app still acts on your Mac's real tunnels, so a VPN that is already up can be adopted and then stopped from it. Run `apps/macos/scripts/run.sh --installed-home` to stop the installed Peony and use your real home instead.

| Path | What |
| --- | --- |
| `packages/core` | Profiles, validation, log parsers and reachability, shared with the helper. Has the tests. |
| `apps/macos` | The app, its panel views, the root helper, the `peony` command, and the snapshot renderer. |
| `apps/web` | The site. It shows the panel snapshots from `apps/macos/Design`. |

Describe a change to the app with `bun changeset`. When changesets reach `main`, a workflow opens a "Version Packages" pull request; merging it bumps the version, tags it and publishes the `.dmg`, and [the tap](https://github.com/PunGrumpy/homebrew-tap) picks it up within the hour.

The site deploys with each release, not on every push to `main`, so it never links to a download that isn't there yet. To publish a change that only touches the site, run the **Deploy website** workflow.

See [CONTRIBUTING](.github/CONTRIBUTING.md) and the [security policy](.github/SECURITY.md).

## License

[MIT](LICENSE)
