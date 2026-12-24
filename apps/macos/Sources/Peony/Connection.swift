import Foundation
import Observation
import OSLog
import PeonyCore
import PeonyUI

/// The one tunnel that's up, or on its way. Peony keeps a single connection on
/// purpose: two VPNs fighting over routes and DNS is the problem it exists to solve.
@Observable
final class Connection {
  private(set) var profileID: UUID?
  /// The VPN a switch is heading to, while the old tunnel leaves.
  private(set) var nextProfileID: UUID?
  private(set) var state: TunnelState = .off {
    didSet { if state.address == nil { stopLooking() } }
  }
  private(set) var since: Date?
  /// How long the last switch took, once every host was checked. Nil until then, and for a tunnel Peony adopted.
  private(set) var timing: SwitchTiming?
  /// The tunnel tool's output, for the log window.
  private(set) var log: [LogLine] = []

  /// Whether a browser sign-in window is waiting on the user.
  var isSigningIn: Bool { browser.isOpen }

  /// Called when a tunnel comes up, whichever way it got there, so checks start with it.
  @ObservationIgnored var onUp: ((UUID) -> Void)?
  @ObservationIgnored private var process: TunnelProcess?
  @ObservationIgnored private var daemonUp: Task<Command.Result, Error>?
  @ObservationIgnored private var kind: Profile.Kind?
  /// The looks at a daemon that may be between two states. `state` ends them once the tunnel isn't on.
  @ObservationIgnored private var looks: Looks?
  @ObservationIgnored private var looking: Task<Void, Never>?
  @ObservationIgnored private var macIsAsleep = false
  @ObservationIgnored private var before = InterfaceSnapshot(ipv4: [:])
  @ObservationIgnored private var failure: TunnelFailure?
  /// Bumped by each connect, so one that was superseded while suspended can tell.
  @ObservationIgnored private var attempt = 0
  @ObservationIgnored private var clock: SwitchClock?
  @ObservationIgnored private var nextLogID = 0
  @ObservationIgnored private var fortiParser = FortiLogParser()
  @ObservationIgnored private let browser = BrowserSignIn()
  @ObservationIgnored private var openVPNParser = OpenVPNLogParser()
  @ObservationIgnored private let logger = Logger(subsystem: "app.peony", category: "connection")

  // MARK: Connect

  enum NetBirdLogin { case silent, interactive }

  func connect(_ profile: Profile, netBirdLogin: NetBirdLogin) async {
    if state == .connecting, profileID == profile.id, browser.isOpen {
      browser.focus()
      return
    }
    // Taken before the teardown, because disconnect() ends by clearing the clock.
    let clicked = ContinuousClock.now
    if profileID != nil, state != .off {
      nextProfileID = profile.id
      await disconnect()
      nextProfileID = nil
    }
    var newClock = SwitchClock(start: clicked)
    newClock.tornDown()
    clock = newClock
    timing = nil
    attempt += 1
    let current = attempt
    profileID = profile.id
    kind = profile.kind
    UserDefaults.standard.set(profile.id.uuidString, forKey: Self.lastProfileKey)
    state = .connecting
    since = nil
    failure = nil
    log.removeAll()
    fortiParser = FortiLogParser()
    openVPNParser = OpenVPNLogParser()
    before = InterfaceSnapshot.current()

    let problem = await preflight(profile)
    // The user may have picked another VPN, or cancelled, while preflight ran.
    guard attempt == current, state == .connecting else { return }
    if let problem {
      state = .failed(problem)
      return
    }

    var secret = ""
    if profile.needsPassword || profile.keepsConfigInKeychain {
      switch Keychain.secret(for: profile.id) {
      case .secret(let saved):
        secret = saved
      case .missing:
        state = .failed(TunnelFailure(message: "\(profile.name) doesn't have a password yet.", fix: .editProfile))
        return
      case .locked:
        state = .failed(TunnelFailure(
          message: "Peony was updated and can't read the password saved by the old version. Enter it once more in Settings.",
          fix: .editProfile))
        return
      }
    }

    switch profile.kind {
    case .forti(let settings):
      let credential: HelperRequest.FortiRequest.Credential
      switch settings.login {
      case .password(let username):
        credential = .password(username: username, password: secret)
      case .browser:
        guard let url = settings.samlStartURL else {
          state = .failed(TunnelFailure(message: "\(profile.name)'s server address isn't valid.", fix: .editProfile))
          return
        }
        clock?.signInBegan()
        let cookie = await browser.cookie(from: url, host: settings.host)
        guard attempt == current, state == .connecting else { return }
        clock?.signInEnded()
        // Closing the window is a cancel, not a failure.
        guard let cookie else {
          finish()
          return
        }
        credential = .cookie(cookie)
      }
      launchHelper(.forti(.init(
        host: settings.host, port: settings.port, credential: credential,
        trustedCert: settings.trustedCert, realm: settings.realm)))

    case .openConnect(let settings):
      let request = HelperRequest.openConnect(.init(
        server: settings.server, serverProtocol: settings.serverProtocol, username: settings.username,
        password: secret, serverCert: settings.serverCert))
      launchHelper(request)

    case .wireGuard(let settings):
      let request = HelperRequest.wireGuardUp(.init(
        interfaceName: settings.interfaceName, config: secret))
      let result = await runHelper(request)
      guard attempt == current, state == .connecting else { return }
      appendLog(result.output)
      if result.status == 0 {
        markUp()
      } else {
        state = .failed(failure ?? TunnelFailure(message: lastErrorLine(result.output) ?? "wg-quick couldn't bring the tunnel up.", fix: .editProfile))
      }

    case .openVPN(let settings):
      var password = ""
      if profile.needsPassword {
        guard case .secret(let saved) = Keychain.secret(for: profile.id, .openVPNPassword) else {
          state = .failed(TunnelFailure(message: "Peony can't read the password saved for \(profile.name). Enter it once more in Settings.", fix: .editProfile))
          return
        }
        password = saved
      }
      launchHelper(.openVPN(.init(config: secret, username: settings.username, password: password)))

    case .netBird(let settings):
      var arguments = ["up"]
      let silent = netBirdLogin == .silent
      if silent { arguments.append("--no-browser") }
      if !settings.managementURL.isEmpty { arguments += ["--management-url", settings.managementURL] }
      await bringUp(.netBird, attempt: current, arguments: arguments, login: netBirdLogin,
                    fallback: "NetBird didn't connect. Check the NetBird service and try again.")

    case .tailscale:
      // Bare `up` keeps the exit node and other settings chosen in Tailscale,
      // but would wait on a browser if nobody is signed in.
      let status = await Daemon.tailscale.status()
      guard attempt == current, state == .connecting else { return }
      guard let status, !status.needsLogin else {
        state = .failed(TunnelFailure(message: "Tailscale isn't running, signed in or approved yet. Open the Tailscale app, finish signing in, then connect again."))
        return
      }
      await bringUp(.tailscale, attempt: current, arguments: ["up"], fallback: "Tailscale didn't connect.")
    }
  }

  private func bringUp(_ daemon: Daemon, attempt current: Int, arguments: [String],
                       login: NetBirdLogin? = nil, fallback: String) async {
    let task = Task {
      // With --no-browser, NetBird prints the challenge and waits for SSO instead of exiting.
      try await Command.run(daemon.executable, arguments: arguments,
                            timeout: login == .silent ? .seconds(30) : nil,
                            stopAtPrompt: login == .silent ? "Use this URL to log in:" : nil)
    }
    daemonUp = task
    let result = await task.result
    guard attempt == current, state.wantsOn else { return }
    daemonUp = nil
    if case .failure(is Command.Prompted) = result {
      if state == .connecting { state = .failed(.netBirdSignIn) }
      return
    }
    // An interactive response can include a one-time URL. Keep it out of the log and socket.
    let output = login == .interactive ? nil : try? result.get().text
    if let output { appendLog(output) }
    await refreshDaemon()
    guard attempt == current, state == .connecting else { return }
    state = .failed(TunnelFailure(message: output.flatMap(lastErrorLine) ?? fallback))
  }

  /// Catches what would otherwise fail deep inside a root process, with a fix the user can act on.
  private func preflight(_ profile: Profile) async -> TunnelFailure? {
    let tool = VPNType(profile.kind).tool
    if AppTools.find(tool.name) == nil {
      return TunnelFailure(
        message: "\(profile.kindTitle) needs \(tool.name), which isn't installed yet.",
        fix: .installTool(name: tool.name, command: tool.install))
    }
    if profile.kind.daemon != nil { return nil }
    if await HelperInstaller.status() != .installed {
      return TunnelFailure(
        message: "Peony needs a one-time admin approval to set up routes and DNS for VPNs.",
        fix: .installHelper)
    }
    if profile.needsPassword || profile.keepsConfigInKeychain {
      if !Keychain.hasSecret(for: profile.id) {
        let what = profile.keepsConfigInKeychain ? "a configuration" : "a password"
        return TunnelFailure(message: "\(profile.name) doesn't have \(what) yet.", fix: .editProfile)
      }
    }
    if case .openVPN = profile.kind, profile.needsPassword, !Keychain.hasSecret(for: profile.id, .openVPNPassword) {
      return TunnelFailure(message: "\(profile.name) doesn't have a password yet.", fix: .editProfile)
    }
    return nil
  }

  // MARK: Adopt

  static let lastProfileKey = "lastProfileID"

  /// Picks up a tunnel that's already running: one Peony started before it was quit,
  /// crashed or updated, or a NetBird or Tailscale connection made elsewhere. Without this the panel
  /// would say "Not connected" over a live tunnel, and connecting again would stack a second one.
  func adopt(from profiles: [Profile]) async {
    guard state == .off else { return }
    let last = UserDefaults.standard.string(forKey: Self.lastProfileKey).flatMap(UUID.init)
    let lastProfile = profiles.first { $0.id == last }
    let snapshot = InterfaceSnapshot.current()

    func running(_ name: String) async -> Bool {
      (try? await Command.run("/usr/bin/pgrep", arguments: ["-x", name], timeout: Daemon.answerTimeout))?.succeeded == true
    }

    if await running("openfortivpn"), let address = snapshot.fortiAddress {
      let profile = lastProfile.flatMap { if case .forti = $0.kind { $0 } else { nil } }
        ?? profiles.first { if case .forti = $0.kind { true } else { false } }
      take(profile, address: address)
    } else if await running("openconnect") {
      let profile = lastProfile.flatMap { if case .openConnect = $0.kind { $0 } else { nil } }
        ?? profiles.first { if case .openConnect = $0.kind { true } else { false } }
      take(profile, address: snapshot.ipv4.first { $0.key.hasPrefix("utun") && !InterfaceSnapshot.isCGNAT($0.value) }?.value ?? "")
    } else if await running("openvpn") {
      let profile = lastProfile.flatMap { if case .openVPN = $0.kind { $0 } else { nil } }
        ?? profiles.first { if case .openVPN = $0.kind { true } else { false } }
      take(profile, address: snapshot.ipv4.first { $0.key.hasPrefix("utun") && !InterfaceSnapshot.isCGNAT($0.value) }?.value ?? "")
    } else {
      for profile in profiles where profile.kind.daemon != nil {
        profileID = profile.id
        kind = profile.kind
        await refreshDaemon()
        if state != .off { break }
        profileID = nil
        kind = nil
      }
    }
  }

  private func take(_ profile: Profile?, address: String) {
    guard let profile else { return }
    profileID = profile.id
    kind = profile.kind
    state = .on(address: address)
    since = nil
    logger.info("Adopted a running \(profile.kindTitle, privacy: .public) tunnel")
    onUp?(profile.id)
  }

  // MARK: Disconnect

  func disconnect() async {
    browser.cancel()
    guard state != .off, let kind else {
      state = .off
      return
    }
    let wasUp = state.address != nil
    state = .disconnecting

    switch kind {
    case .forti, .openConnect, .openVPN:
      let hadTunnel = process != nil || wasUp
      if let process {
        // sudo relays SIGINT to the helper, which passes it to the tunnel so it can tear down routes.
        let ending = await process.stop(Self.teardownPlan(for: kind))
        if self.process === process { self.process = nil }
        if ending == .abandoned { _ = await runHelper(.stop) }
      } else if wasUp {
        // Adopted: nothing else can reach it.
        _ = await runHelper(.stop)
      }
      if hadTunnel {
        for _ in 0..<80 where InterfaceSnapshot.current().fortiAddress != nil {
          try? await Task.sleep(for: .milliseconds(100))
        }
      }
    case .wireGuard(let settings):
      let result = await runHelper(.wireGuardDown(interfaceName: settings.interfaceName))
      appendLog(result.output)
    case .netBird, .tailscale:
      // A late `up` can reconnect the old VPN after `down`, even if we discard its result.
      if let daemonUp {
        daemonUp.cancel()
        _ = await daemonUp.result
        self.daemonUp = nil
      }
      if let daemon = kind.daemon { _ = try? await Command.run(daemon.executable, "down") }
    }
    finish()
  }

  private static func teardownPlan(for kind: Profile.Kind) -> TeardownPlan {
    if case .forti = kind { .forti } else { .plain }
  }

  /// Ends the tunnel without waiting, for when the app quits.
  func hangUp() {
    process?.interrupt()
  }

  private func finish() {
    state = .off
    since = nil
    process = nil
    clock = nil
    timing = nil
  }

  /// Called once the first pass of host checks is in (or at once with no hosts), which ends a switch.
  func hostsChecked() {
    guard timing == nil, let result = clock?.checked() else { return }
    timing = result
    log.append(LogLine(id: nextLogID, text: result.summary))
    nextLogID += 1
    // .notice, because .info isn't kept once the log stream closes.
    logger.notice("\(result.summary, privacy: .public)")
  }

  /// Replaces the shown failure's message after its fix button was tried and didn't work. The fix stays offered.
  func fixDidNotWork(_ message: String) {
    guard case .failed(var failure) = state else { return }
    failure.message = message
    state = .failed(failure)
  }

  // MARK: Monitoring

  /// Called on every interface change. Tunnels without a supervising process
  /// (WireGuard, NetBird, Tailscale) are only noticed going away this way.
  func interfacesChanged() async {
    guard let kind, state.address != nil || state == .connecting else { return }
    switch kind {
    case .netBird, .tailscale:
      await refreshDaemon()
    case .wireGuard:
      if newAddress() == nil, state.address != nil {
        state = .failed(TunnelFailure(message: "The WireGuard interface went away.", wasConnected: true))
      }
    case .forti, .openConnect, .openVPN:
      if case .on(let address) = state, address.isEmpty, let found = newAddress() {
        state = .on(address: found)
      }
    }
  }

  private func refreshDaemon() async {
    guard state.address == nil else {
      lookUntilSettled()
      return
    }
    let current = attempt
    let previous = state
    guard let status = await kind?.daemon?.status(), attempt == current, state == previous else { return }
    if status.isConnected, state != .disconnecting {
      state = .on(address: status.address ?? "")
      since = .now
      clock?.up()
      if let profileID { onUp?(profileID) }
    }
  }

  // MARK: Following a daemon

  private struct Looks {
    var left: Int
    var offIsFinal: Bool

    /// After an interface change. NetBird waits up to 2 s before its first retry, then needs a round trip
    /// to its server to learn whether the sign-in still holds.
    static let whileAwake = Looks(left: 10, offIsFinal: true)
    /// After a wake. NetBird was seen to stay off for 5 s before it turned itself back on, with the network
    /// already up. A slower network adds to that, and then come the waits above.
    static let afterWake = Looks(left: 30, offIsFinal: false)
  }

  /// NetBird turns itself off when the Mac goes to sleep and back on when it wakes, so until then
  /// "off" says nothing about the tunnel.
  func macWillSleep() {
    macIsAsleep = true
    stopLooking()
  }

  func macDidWake() {
    macIsAsleep = false
    guard state.address != nil else { return }
    looks = .afterWake
    lookUntilSettled()
  }

  /// Asks the daemon of a tunnel that shows on, once a second until its answer is final. An interface
  /// change meanwhile asks at once, but doesn't start the count again.
  private func lookUntilSettled() {
    guard let daemon = kind?.daemon else { return }
    looks = looks ?? .whileAwake
    looking?.cancel()
    looking = Task {
      while !Task.isCancelled {
        let status = await daemon.status()
        guard !Task.isCancelled else { return }
        conclude(from: status) // Cancels this task once the answer is final.
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private func conclude(from status: DaemonStatus?) {
    switch status?.phase {
    case .connected:
      state = .on(address: status?.address ?? "")
      stopLooking()
    case .needsLogin:
      guard case .netBird = kind else {
        finish()
        return
      }
      state = .failed(TunnelFailure(
        message: "Your NetBird sign-in expired. Select Sign In to continue in your browser.",
        fix: .signInToNetBird, wasConnected: true))
      since = nil
    case .off where looks?.offIsFinal == true && !macIsAsleep:
      finish()
    case .off, .connecting, nil:
      looks?.left -= 1
      if macIsAsleep {
        stopLooking() // The wake looks again.
      } else if looks?.left == 0 {
        // A daemon that doesn't answer hasn't said the tunnel is gone.
        if status == nil { stopLooking() } else { finish() }
      }
    }
  }

  private func stopLooking() {
    looks = nil
    looking?.cancel()
    looking = nil
  }

  // MARK: Helper process

  private func launchHelper(_ request: HelperRequest) {
    let instance = TunnelProcess(executable: "/usr/bin/sudo", arguments: ["-n", Helper.installedPath, "run"])
    // A client that outlived its wait still reports lines and an exit. Only the current one counts.
    do {
      try instance.start(
        input: (try? JSONEncoder().encode(request)) ?? Data(),
        onLine: { [weak self, weak instance] line in
          Task { @MainActor in
            guard let self, let instance, self.process === instance else { return }
            self.appendLog([line])
          }
        },
        onExit: { [weak self, weak instance] status in
          Task { @MainActor in
            guard let self, let instance, self.process === instance else { return }
            self.processEnded(status: status)
          }
        })
      process = instance
    } catch {
      logger.error("Couldn't launch the helper: \(error.localizedDescription, privacy: .public)")
      state = .failed(TunnelFailure(message: "Couldn't start Peony's helper.", fix: .installHelper))
    }
  }

  private func runHelper(_ request: HelperRequest) async -> (status: Int32, output: String) {
    let payload = (try? JSONEncoder().encode(request)) ?? Data()
    do {
      let result = try await Command.run("/usr/bin/sudo", arguments: ["-n", Helper.installedPath, "run"], input: payload)
      return (result.status, result.text)
    } catch {
      return (-1, error.localizedDescription)
    }
  }

  private func parse(_ line: String) -> TunnelEvent? {
    switch kind {
    case .forti: fortiParser.consume(line)
    case .openConnect: OpenConnectLogParser().consume(line)
    case .openVPN: openVPNParser.consume(line)
    default: nil
    }
  }

  private func handle(_ event: TunnelEvent) {
    switch event {
    case .tunnelUp:
      markUp()
    case .authenticationFailed:
      let usesBrowser = if case .forti(let settings) = kind, case .browser = settings.login { true } else { false }
      failure = TunnelFailure(
        message: usesBrowser ? "The server didn't accept the browser sign-in. Try connecting again." : "The server rejected the username or password.",
        fix: usesBrowser ? nil : .editProfile)
    case .certificateRejected(let pin):
      failure = TunnelFailure(
        message: "The server's certificate isn't trusted. If your admin confirms it, Peony can trust it for this VPN.",
        fix: pin.map { .trustCertificate(pin: $0) } ?? .editProfile)
    case .sudoNeedsPassword:
      failure = TunnelFailure(message: "Peony's helper isn't set up for this account.", fix: .installHelper)
    case .error(let message):
      if failure == nil { failure = TunnelFailure(message: message) }
    }
  }

  private func markUp() {
    since = .now
    clock?.up()
    state = .on(address: newAddress() ?? "")
    if let profileID { onUp?(profileID) }
  }

  private func processEnded(status: Int32) {
    process = nil
    logger.info("Tunnel process exited with status \(status)")
    switch state {
    case .disconnecting, .off:
      break
    case .on:
      var dropped = failure ?? TunnelFailure(message: "The connection dropped.")
      dropped.wasConnected = true
      state = .failed(dropped)
      since = nil
    case .connecting, .failed:
      state = .failed(failure ?? TunnelFailure(message: "The tunnel stopped before it came up (exit \(status))."))
    }
  }

  // MARK: Helpers

  /// The address of whichever interface appeared since connecting began.
  private func newAddress() -> String? {
    let now = InterfaceSnapshot.current().ipv4
    return now.first { name, address in
      before.ipv4[name] != address && (name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("tun"))
    }?.value
  }

  private func appendLog(_ text: String) {
    appendLog(text.components(separatedBy: "\n"))
  }

  private func appendLog(_ lines: [String]) {
    for line in lines where !line.isEmpty {
      log.append(LogLine(id: nextLogID, text: line))
      nextLogID += 1
      if let event = parse(line) { handle(event) }
    }
    // Trimmed once per chunk rather than per line.
    if log.count > 500 { log.removeFirst(log.count - 500) }
  }

  private func lastErrorLine(_ output: String) -> String? {
    output.components(separatedBy: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .last { !$0.isEmpty }
      .map { $0.hasPrefix("ERROR:") ? $0.dropFirst(6).trimmingCharacters(in: .whitespaces) : $0 }
  }
}
