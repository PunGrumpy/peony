import AppKit
import Observation
import OSLog
import PeonyCore
import PeonyUI
import ServiceManagement

@Observable
final class AppModel {
  let store = ProfileStore()
  let connection = Connection()

  private(set) var destinations: [DestinationStatus] = []
  /// Advances while connecting, so the menu bar flower blooms.
  private(set) var bloomStep = 0
  private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
  /// The settings window's pane. It outlives the window, so reopening Settings shows the last one.
  var settingsSelection: SettingsSelection? = .general
  /// Whether the settings window shows the Add VPN sheet.
  var isAddingVPN = false
  /// Unsaved edits, by VPN. Kept here rather than in the editor, so moving to another pane, or
  /// closing the window, never loses what was typed. A VPN has an entry only while it differs.
  private(set) var drafts: [UUID: ProfileDraft] = [:]
  private(set) var helperStatus = HelperInstaller.Status.missing
  private(set) var helperNotice: String?
  private(set) var loginNotice: String?
  /// The UserDefaults key behind Settings › General › "Switch from anywhere". Off unless chosen: a stray
  /// press can drop a VPN that signs in through a browser, and only a person can bring it back.
  static let globalShortcutsKey = "globalShortcuts"
  private(set) var globalShortcutsEnabled = UserDefaults.standard.bool(forKey: AppModel.globalShortcutsKey)
  /// Counts every connect and disconnect anyone asked for, from the menu or `peony`, so a request
  /// waiting on the tunnel can tell when another one replaced it.
  @ObservationIgnored private(set) var intent = 0

  @ObservationIgnored private var lastSnapshot: InterfaceSnapshot?
  @ObservationIgnored private var probeTask: Task<Void, Never>?
  @ObservationIgnored private var probeRun = 0
  @ObservationIgnored private var interfaceCheck: Task<Void, Never>?
  @ObservationIgnored private var interfaceWatcher: InterfaceWatcher?
  #if DEBUG
  @ObservationIgnored private var systemEventReplay: SystemEventReplay?
  #endif
  @ObservationIgnored private var control: ControlServer?
  @ObservationIgnored private var shortcuts: GlobalShortcuts?
  /// Set once `adopt` has run, so no press acts on a tunnel Peony hasn't found yet.
  @ObservationIgnored private var hasAdopted = false
  @ObservationIgnored private let logger = Logger(subsystem: "app.peony", category: "app")

  init() {
    connection.onUp = { [weak self] id in
      guard let self, let profile = store.profile(id) else { return }
      startProbing(profile)
    }
    Task { [weak self] in
      guard let self else { return }
      await connection.adopt(from: store.profiles)
      // Opened only now, so a request from `peony` never races adoption.
      let control = ControlServer(model: self)
      control.start()
      self.control = control
      hasAdopted = true
      applyGlobalShortcuts()
    }
    refreshHelperStatus()
    interfaceWatcher = InterfaceWatcher { [weak self] in self?.interfacesMayHaveChanged() }
    let workspace = NSWorkspace.shared.notificationCenter
    workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.connection.macWillSleep() }
    }
    workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { self?.connection.macDidWake() }
    }
    #if DEBUG
    systemEventReplay = SystemEventReplay { [weak self] in
      self?.lastSnapshot = nil // The real interfaces are the same, and an unchanged snapshot is skipped.
      self?.interfacesMayHaveChanged()
    }
    #endif
  }

  // MARK: Panel

  var panelState: PanelState {
    PanelState(
      routes: store.profiles.map { profile in
        Route(id: profile.id, name: profile.name, kind: routeKind(profile.kind), endpoint: profile.endpoint)
      },
      activeRouteID: connection.profileID,
      nextRouteID: connection.nextProfileID,
      lastRouteID: UserDefaults.standard.string(forKey: Connection.lastProfileKey).flatMap(UUID.init),
      connection: connection.state,
      connectedSince: connection.since,
      readyIn: connection.timing?.readyText,
      destinations: destinations
    )
  }

  /// What the menu bar shows: petals filled, the active VPN's name, whether it failed or dropped,
  /// and the state in words for VoiceOver.
  var menuBar: (petals: Int, title: String?, alert: Bool, status: String) {
    let name = connection.profileID.flatMap { store.profile($0)?.name }
    let title = name.map(MenuBarLabel.shortened)
    let vpn = name ?? "VPN"
    switch connection.state {
    case .on: return (PeonyMark.shapeCount, title, false, "Peony, connected to \(vpn)")
    case .connecting: return (bloomStep, title.map { "\($0)…" }, false, "Peony, connecting to \(vpn)")
    case .disconnecting:
      let next = connection.nextProfileID.flatMap { store.profile($0)?.name }
      return (bloomStep, next.map { "\(MenuBarLabel.shortened($0))…" }, false, next.map { "Peony, connecting to \($0)" } ?? "Peony, disconnecting")
    case .off: return (0, nil, false, "Peony, not connected")
    case .failed(let failure):
      return (0, nil, true, failure.wasConnected ? "Peony, disconnected from \(vpn)" : "Peony, couldn't connect to \(vpn)")
    }
  }

  func actions(openSettings: @escaping () -> Void) -> PanelActions {
    PanelActions(
      connect: { [weak self] id in self?.connect(id) },
      disconnect: { [weak self] in self?.disconnect() },
      retry: { [weak self] in
        guard let self, let id = connection.profileID else { return }
        connect(id)
      },
      fix: { [weak self] fix in self?.apply(fix, openSettings: openSettings) },
      addVPN: { [weak self] in
        self?.isAddingVPN = true
        openSettings()
      },
      edit: { [weak self] id in
        self?.settingsSelection = .profile(id)
        openSettings()
      },
      openSettings: openSettings,
      quit: { NSApp.terminate(nil) }
    )
  }

  // MARK: Connecting

  /// The switch on a VPN's page in Settings.
  func setOn(_ isOn: Bool, _ id: UUID) {
    if !isOn {
      disconnect()
    } else if connection.profileID == id, connection.state.failure?.fix == .signInToNetBird {
      connect(id, netBirdLogin: .interactive)
    } else {
      connect(id)
    }
  }

  /// Returns the work it started, so a waiting `peony` request knows when the tunnel shows this attempt.
  @discardableResult
  func connect(_ id: UUID, netBirdLogin: Connection.NetBirdLogin = .silent) -> Task<Void, Never>? {
    guard let profile = store.profile(id) else { return nil }
    intent += 1
    stopProbing()
    destinations = []
    startBlooming()
    return Task {
      await connection.connect(profile, netBirdLogin: netBirdLogin)
    }
  }

  @discardableResult
  func disconnect() -> Task<Void, Never> {
    intent += 1
    stopProbing()
    destinations = []
    startBlooming()
    return Task { await connection.disconnect() }
  }

  /// Built from the same live state the panel reads, at the moment of asking.
  var controlSnapshot: ControlSnapshot {
    let profiles = store.profiles
    let vpn = connection.profileID.map { id in
      ControlSnapshot.VPNRef(id: id, name: profiles.first { $0.id == id }?.name ?? "Removed VPN")
    }
    return ControlSnapshot(
      tunnel: ControlSnapshot.Tunnel(
        connection.state, vpn: vpn, since: connection.since, signingIn: connection.isSigningIn,
        destinations: destinations, timing: connection.timing),
      vpns: profiles.map(ControlSnapshot.VPN.init))
  }

  func quit() {
    control?.stop()
    connection.hangUp()
  }

  private func apply(_ fix: TunnelFailure.Fix, openSettings: () -> Void) {
    switch fix {
    case .signInToNetBird:
      guard connection.state.failure?.fix == fix, let id = connection.profileID else { return }
      connect(id, netBirdLogin: .interactive)
    case .installHelper:
      do {
        try HelperInstaller.install()
        refreshHelperStatus()
        if let id = connection.profileID { connect(id) }
      } catch let error as HelperInstaller.InstallError where error.isCancelled {
        // The person dismissed the password prompt, so there is nothing to report.
      } catch {
        logger.error("Helper install failed: \(error.localizedDescription, privacy: .public)")
        connection.fixDidNotWork("The helper wasn't installed. \(error.localizedDescription)")
      }
    case .installTool(_, let command):
      Terminal.run(command)
    case .trustCertificate(let pin):
      guard let id = connection.profileID, var profile = store.profile(id), confirmTrust(pin, for: profile) else { return }
      switch profile.kind {
      case .forti(var settings):
        settings.trustedCert = pin
        profile.kind = .forti(settings)
      case .openConnect(var settings):
        settings.serverCert = pin
        profile.kind = .openConnect(settings)
      default:
        return
      }
      try? store.save(profile, secret: nil) // No secret, so nothing to fail.
      connect(id)
    case .editProfile:
      settingsSelection = connection.profileID.map(SettingsSelection.profile) ?? .general
      openSettings()
    }
  }

  /// Trusting a certificate is the one choice here that weakens security, so it's never one click.
  private func confirmTrust(_ pin: String, for profile: Profile) -> Bool {
    let alert = NSAlert()
    alert.messageText = "Trust this server for \(profile.name)?"
    alert.informativeText = """
      \(profile.endpoint) presented a certificate macOS doesn't trust. Only continue if your admin confirms this fingerprint:

      \(pin)
      """
    alert.addButton(withTitle: "Trust")
    alert.addButton(withTitle: "Cancel")
    alert.alertStyle = .warning
    NSApp.activate()
    return alert.runModal() == .alertFirstButtonReturn
  }

  // MARK: Settings

  func refreshHelperStatus() {
    Task { helperStatus = await HelperInstaller.status() }
  }

  func installHelper() {
    do {
      try HelperInstaller.install()
      helperNotice = nil
    } catch let error as HelperInstaller.InstallError where error.isCancelled {
      helperNotice = nil
    } catch {
      helperNotice = error.localizedDescription
    }
    refreshHelperStatus()
  }

  func uninstallHelper() {
    do {
      try HelperInstaller.uninstall()
      helperNotice = nil
    } catch {
      helperNotice = error.localizedDescription
    }
    refreshHelperStatus()
  }

  func setOpensAtLogin(_ enabled: Bool) {
    do {
      if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
      loginNotice = nil
    } catch {
      loginNotice = "macOS didn't allow opening at login. Move Peony to Applications and try again."
    }
    opensAtLogin = SMAppService.mainApp.status == .enabled
  }

  func setGlobalShortcuts(_ enabled: Bool) {
    UserDefaults.standard.set(enabled, forKey: Self.globalShortcutsKey)
    globalShortcutsEnabled = enabled
    applyGlobalShortcuts()
  }

  private func applyGlobalShortcuts() {
    guard hasAdopted else { return }
    if globalShortcutsEnabled {
      let shortcuts = shortcuts ?? GlobalShortcuts { [weak self] in self?.pressed($0) }
      self.shortcuts = shortcuts
      shortcuts.enable()
    } else {
      shortcuts?.disable()
    }
  }

  /// Decides like `peony connect` and `peony disconnect`, then acts exactly as a click would.
  private func pressed(_ shortcut: GlobalShortcut) {
    guard let goal = shortcut.action(among: store.profiles.map(\.id), tunnel: controlSnapshot.tunnel) else { return }
    switch goal {
    case .up(let id): connect(id)
    case .down: disconnect()
    }
  }

  // MARK: Editing VPNs

  /// The form as saved, with whether the Keychain holds its secrets.
  func savedDraft(_ profile: Profile) -> ProfileDraft {
    ProfileDraft(
      profile,
      hasSavedSecret: Keychain.hasSecret(for: profile.id),
      hasSavedOpenVPNPassword: Keychain.hasSecret(for: profile.id, .openVPNPassword))
  }

  func draft(_ profile: Profile) -> ProfileDraft {
    drafts[profile.id] ?? savedDraft(profile)
  }

  /// Keeps an edit, or forgets it once it matches what's saved again.
  func setDraft(_ draft: ProfileDraft, for profile: Profile) {
    drafts[profile.id] = draft == savedDraft(profile) ? nil : draft
  }

  func revert(_ id: UUID) {
    drafts[id] = nil
  }

  /// Writes the Keychain first, then the list. Throws what the Keychain refused.
  func save(_ saved: ProfileDraft.Saved) throws {
    try store.save(saved.profile, secret: saved.secret, openVPNPassword: saved.openVPNPassword)
    drafts[saved.profile.id] = nil
  }

  /// Turns the VPN off first if it's connected, then selects its neighbour in the list.
  func delete(_ id: UUID) {
    if connection.profileID == id { disconnect() }
    let ids = store.profiles.map(\.id)
    let index = ids.firstIndex(of: id)
    store.delete(id)
    drafts[id] = nil
    let remaining = store.profiles.map(\.id)
    settingsSelection = index.flatMap { remaining.indices.contains($0) ? remaining[$0] : remaining.last }
      .map(SettingsSelection.profile) ?? .general
  }

  // MARK: Background work

  /// A tunnel coming up changes several keys in a burst; this checks once when it settles,
  /// so a daemon's status command isn't run for each.
  private func interfacesMayHaveChanged() {
    interfaceCheck?.cancel()
    interfaceCheck = Task { [weak self] in
      guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
      await self?.checkInterfaces()
    }
  }

  private func checkInterfaces() async {
    let snapshot = InterfaceSnapshot.current()
    guard snapshot != lastSnapshot else { return }
    lastSnapshot = snapshot
    await connection.interfacesChanged()
  }

  /// Shows each destination as soon as it answers, and rechecks while the tunnel stays up.
  private func startProbing(_ profile: Profile) {
    stopProbing()
    let targets = profile.destinations.compactMap(Probe.Target.init)
    guard !targets.isEmpty else {
      connection.hostsChecked()
      return
    }
    destinations = targets.map { DestinationStatus(target: $0, reachability: .checking) }
    let run = probeRun
    probeTask = Task {
      await Probe.watch(targets) { [weak self] index, milliseconds in
        await self?.record(run: run, index: index, milliseconds: milliseconds)
      }
    }
  }

  /// Ends the current probe run; a result still on its way to the main actor is dropped.
  private func stopProbing() {
    probeTask?.cancel()
    probeTask = nil
    probeRun += 1
  }

  /// The settled flag and the last unanswered host change in one turn, so a waiting `peony`
  /// never sees one without the other.
  private func record(run: Int, index: Int, milliseconds: Int?) {
    guard run == probeRun else { return }
    guard connection.state.address != nil else {
      stopProbing()
      return
    }
    destinations[index].reachability = milliseconds.map { .reachable(milliseconds: $0) } ?? .unreachable
    if !destinations.contains(where: { $0.reachability == .checking }) {
      connection.hostsChecked()
    }
  }

  /// While connecting, the bud fills and holds; the petals arrive with the connection.
  /// Nothing cycles, so the menu bar never flashes.
  private func startBlooming() {
    bloomStep = 1
  }

  private func routeKind(_ kind: Profile.Kind) -> Route.Kind {
    switch kind {
    case .forti: .forti
    case .openConnect: .openConnect
    case .wireGuard: .wireGuard
    case .openVPN: .openVPN
    case .netBird: .netBird
    case .tailscale: .tailscale
    }
  }
}

enum SettingsSelection: Hashable {
  case general
  case agents
  case profile(UUID)
}

/// Opens Terminal running a command, for installs that need the user's own shell (Homebrew).
enum Terminal {
  static func run(_ command: String) {
    let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    let script = """
    tell application "Terminal"
      activate
      do script "\(escaped)"
    end tell
    """
    var error: NSDictionary?
    NSAppleScript(source: script)?.executeAndReturnError(&error)
  }
}
