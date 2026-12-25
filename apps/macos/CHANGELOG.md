# @peony/macos

## 0.6.1

### Patch Changes

- 57b1839: Upgrading Peony with Homebrew no longer removes its helper, so you aren't asked for your password after every upgrade. The upgrade to this version still removes it one last time, so Homebrew and Peony each ask once more. After that, Peony asks only when the helper itself changes. `brew uninstall peony` still removes the helper, and if you cancel its password prompt, running it again finishes the job. If you are still asked after each upgrade, allow your terminal in System Settings > Privacy & Security > App Management.
- d57a217: When NetBird signs you out while its VPN is on, most often because your sign-in expired, Peony now says so and offers Sign In. It used to show the VPN as off, with no reason. This also works when it happens while your Mac sleeps or while the network is slow to come back. While NetBird says it is reconnecting, its VPN stays on in Peony, however long that takes. This needs NetBird 0.67 or later.

## 0.6.0

### Minor Changes

- e5123bd: The panel works like the system's own Wi-Fi panel. One switch at the top turns the VPN off, or turns on the one you used last, and each VPN's state shows in its own row. Right-click a VPN to edit it or copy its IP address. Nine VPNs show before the list scrolls, and a longer list opens at the VPN that's on. Settings and Quit Peony are at the foot; Add VPN and the log are in Settings.
  
  The panel and Settings use the system's material, text sizes and colours, and follow your Mac's accent colour instead of Peony's pink. In Settings, each VPN's page has a switch that turns it on or off, and the sidebar shows each VPN's address under its name.
  
  The log opens at its newest line and stays where you scroll. When you add a VPN with a mistake in it, the form goes to the first field to fix. Long VPN names are shortened in the menu bar, and a new or edited name can be up to 64 characters.

### Patch Changes

- aeca33e: When Peony closes the connection without replying, the `peony` command now always says it isn't answering. Sometimes it said Peony isn't running.
- 067c573: Host checks show the port when it isn't 443, and two ports on one host each show their own result. An IPv6 address is checked as a whole, not with its last part read as a port. Write `[2001:db8::1]:22` to give it one.

## 0.5.0

### Minor Changes

- 5b45b9a: The panel is laid out like the system's own menu bar panels. The headline is its title, with Disconnect or Cancel beside it. VPNs and host checks are flat rows between hairlines, and Add VPN, Settings, Show Log and Quit Peony are rows at the foot with their shortcuts. Open at login is no longer in the panel. It stays in Settings, under General.

### Patch Changes

- cda7b58: General settings group Open at login and Switch from anywhere together, and each row's explanation sits under its title, as in System Settings. The Settings window no longer shows a button that hides its sidebar or a tagline in its title bar.

## 0.4.2

### Patch Changes

- 0f75d7f: The menu bar panel keeps VPNs in place as you switch. A checkmark shows the active VPN, and long lists scroll.
- 0f75d7f: NetBird now connects without opening your browser. If it needs a new login, choose Sign In in the menu bar. Peony also reads large VPN status reports in chunks instead of one byte at a time.

## 0.4.1

### Patch Changes

- 6839e3c: Peony no longer waits forever on a Tailscale or NetBird whose service has stopped answering. After five seconds it moves on, so `peony` and the shortcuts work at launch and a Tailscale connect fails with a message instead of staying on Connecting.
- dafee15: The Delete VPN confirmation says a VPN is in use only while it is on or connecting, and names what Peony removes from the Keychain for that kind of VPN, if anything.
- 756fad0: When a working VPN drops, its row in the panel says Dropped instead of Failed.
- 228169d: Log, Quit and Open at login take clicks in a bigger area and darken under the pointer, and the Open at login switch has an edge you can see when it is off.
- d268040: While Peony connects or switches, the VPNs you can't pick yet are dimmed and hide their shortcut.
- 4c02217: The log window's empty text fits every kind of VPN, and a Copy All button puts the whole log on the clipboard.
- dd273c2: When Peony is running but stuck, `peony` says it isn't answering and to quit and reopen it, instead of saying it isn't running. `peony connect` and `peony disconnect` no longer open the app again or send the request a second time.

## 0.4.0

### Minor Changes

- 62909b1: A VPN that drops or fails to connect now shows in the menu bar: the flower gets a small alert mark instead of looking turned off. The panel says "Disconnected from Work" when a tunnel that was up goes away.

### Patch Changes

- cfb2f6a: Adding a VPN now says what is still missing: press Add and each empty or invalid field explains itself, and the Username field shows that it's required.
- fa7daed: If installing the helper fails, the panel now says why instead of doing nothing. Cancelling the password prompt while installing the helper is no longer shown as an error.
- 0e2cf6e: The panel's grey text is darker and easier to read.
- c4cde95: Picking another VPN while NetBird or Tailscale is still connecting no longer marks the new one as failed.

## 0.3.0

### Minor Changes

- 339100b: Switch VPNs from any app: turn on **Switch from anywhere** in Settings › General, then ⌃⌥⌘1–9 connects a VPN and ⌃⌥⌘0 turns it off. It's off by default.
- 8906bee: Show how long each switch took: the panel says "Ready in 2.4 s" once your hosts are checked, and `peony --json` breaks it down.

### Patch Changes

- 4a83182: Switching away from a FortiGate no longer waits for the old client's slow logout once its tunnel is already gone.
- f3f25bb: Show each host as soon as it answers instead of waiting for the slowest one, and check a failed host again after a second instead of half a minute.
- 403ebdd: Name the VPN you picked while the old one leaves: the panel says "Switching to Lab" and the menu bar shows its name instead of going blank.

## 0.2.0

### Minor Changes

- 0c916ef: Drive Peony from scripts and AI agents with the new `peony` command: `peony list`, `peony status`, `peony connect <name>` and `peony disconnect`, with `--json` output and exit codes that say what happened. `connect` waits until the VPN is on and your hosts are checked, and Peony stays the only thing that starts or stops a tunnel.
- 5bc1621: Let AI agents such as Claude Code, Codex and Cursor list, connect and disconnect your VPNs as native tools: add `peony mcp` to the agent as an MCP server.
- 7263f39: Sign in to FortiGate VPNs that use single sign-on, such as Microsoft Entra, in a browser window. Choose "Browser (SSO)" in the VPN's settings; Peony opens the sign-in page when you connect and remembers your session, so multi-factor prompts stay rare.
- 3df39e9: Settings now looks and behaves like a Mac settings window. It follows your accent color, and adding a VPN opens a sheet whose Add button turns on once the form is complete. Problems show under the field they're about as you type. Changes to a VPN stay put when you look at another pane, marked Edited until you Save or Revert. Optional fields sit under Advanced, and a missing tool shows up with an Install button where you pick the VPN type. You can drop a configuration file onto the editor, and Peony tells you when it can't read one.
  
  A new Agents pane lets you turn agent control off, so `peony` answers "Agents can't control Peony right now" and exits 3. It also adds Peony to Claude Code, Codex or Cursor, or copies the command so you can run it yourself.

## 0.1.2

### Patch Changes

- bcbac8c: If Peony can't read your VPN list, it keeps the file as `profiles-unreadable-<number>.json` in `~/Library/Application Support/Peony` instead of replacing it with an empty list the next time you save.
- 35efc69: Peony checks the hosts you listed for FortiGate, AnyConnect, GlobalProtect and OpenVPN connections too, not only WireGuard, NetBird and Tailscale. Disconnect now turns off a tunnel Peony found already running when it opened.
- 9ee517d: If macOS won't save a password or config to your Keychain, Settings now says so straight away, instead of the next connection failing with "doesn't have a password yet".
- cbecc9f: `brew uninstall peony` now removes Peony's helper and its sudoers rule too, so no root access is left behind. `--zap` still also removes your VPN list and preferences.

## 0.1.1

### Patch Changes

- 8466d67: Routes and reachable hosts now sit together in one rounded group, like System Settings, and the highlight slides to the route you pick. Open at login is a switch. The Settings sidebar highlights in Peony's own style instead of the Mac's blue, gives each VPN an icon, and marks the connected one with a rose dot. Each pane opens with its icon and name.
- d7dd5de: Peony uses less CPU and battery. It hears about network changes from macOS instead of checking every two seconds, stops waking for reachability checks that already finished, and no longer freezes the menu bar while it checks the helper. The log window keeps following new output after its first 500 lines.
- 2d616a4: Settings uses the Mac's own sidebar again, now highlighted in pink unless you picked an accent colour in System Settings. Each pane's name shows in the title bar instead of a large header. A new VPN's kind is picked from a standard menu. Peony now draws with the current macOS look, where it was falling back to the old one.
- 5b53967: Peony connects to OpenVPN servers with the .ovpn file your admin gave you, and refuses any line in it that would run a script or open a file as root.
- ab1649f: The panel opens right under the menu bar again, instead of sometimes hanging well below it.
- c1bebd4: The panel shrinks to fit when its content gets shorter, so it no longer hangs below the menu bar with empty space above it.
- b2204d1: Refresh the panel's look and motion. State changes blur from one to the next instead of snapping. The flower breathes while a VPN connects. Cards and buttons stay visible in dark mode. A failed connection no longer shows the Log button twice.
- 0c80243: Peony connects to Tailscale through its Mac app or Homebrew client, and turns it off when you switch to another VPN.

## 0.1.0

### Minor Changes

- ec38c2f: Peony connects to FortiGate, AnyConnect, GlobalProtect, Pulse, F5, WireGuard and NetBird through their open-source clients. Click a route or press **⌘1** to **⌘9**, and Peony turns any other VPN off first.
- ec38c2f: Once a tunnel is up, Peony checks the hosts you listed and shows how long each took to answer, so "connected" means you can reach them.
- ec38c2f: The menu bar shows the VPN's name while it's on, and the flower blooms while it connects.
- ec38c2f: When a tunnel won't come up, Peony says why in a sentence and offers the fix: trust the server's certificate, install the helper, or install the missing client.
- ec38c2f: Passwords and WireGuard configs are stored in your Keychain. A small root helper sets routes and DNS, and it validates every field it is sent.
