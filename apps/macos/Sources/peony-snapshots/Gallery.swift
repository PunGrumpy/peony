import AppKit
import PeonyCore
import PeonyUI
import SwiftUI

// Every surface of the app against kind data and the worst realistic data.
//
//   peony-snapshots gallery          a window that flips between the datasets; it remembers the last one
//   peony-snapshots break <dir>      every dataset as images, light, dark, right to left and with Increase Contrast
//
// Development only: this tool never ships in Peony.app.

enum Dataset: String, CaseIterable, Identifiable {
  case demo = "Demo data"
  case worst = "Worst case"
  case failed = "Worst failure"
  case switching = "Worst switch"
  case empty = "Empty"
  case one = "One"
  case thousand = "1,000 VPNs"

  var id: Self { self }

  var panel: PanelState {
    let since = Date(timeIntervalSince1970: 1_700_000_000)
    let long = Self.worstRoutes
    return switch self {
    case .demo:
      PanelState(
        routes: Self.demoRoutes, activeRouteID: Self.demoRoutes[0].id, connection: .on(address: "10.122.0.8"),
        connectedSince: since, timerPausedAt: since.addingTimeInterval(754), readyIn: "Ready in 2.4 s",
        destinations: Self.checks(["gitlab.acme.co", "10.11.219.9"], [23, 31]))
    case .worst:
      // Left on for 53 days, with every host problem at once.
      PanelState(
        routes: long, activeRouteID: long[0].id, connection: .on(address: "100.127.255.254"),
        connectedSince: since, timerPausedAt: since.addingTimeInterval(1_284 * 3600 + 1_439), readyIn: "Ready in 128.4 s",
        destinations: Self.checks(
          ["grafana.observability.prod.northwind-industries-holdings.example.com:3000",
           "10.11.219.9:22", "10.11.219.9:5432", "2001:db8:85a3::8a2e:370:7334"],
          [nil, 0, 2999, nil]))
    case .failed:
      PanelState(routes: long, activeRouteID: long[0].id, connection: .failed(TunnelFailure(message: Self.clientOutput, fix: .editProfile)))
    case .switching:
      // The VPN being switched to is the last of twelve, so the list has to scroll to show it.
      PanelState(routes: long, activeRouteID: long[0].id, nextRouteID: long[11].id, connection: .disconnecting)
    case .empty: PanelState()
    case .one:
      PanelState(
        routes: [Route(name: "J", kind: .wireGuard, endpoint: "wg0")], activeRouteID: nil, connection: .off)
    case .thousand:
      PanelState(routes: (1...1000).map { Route(name: "Site \($0)", kind: .forti, endpoint: "vpn-\($0).example.com") })
    }
  }

  var profile: Profile {
    switch self {
    case .demo, .empty, .one, .thousand:
      Profile(name: "Office", kind: .forti(.init(host: "vpn.acme.co", login: .password(username: "alex"))), destinations: ["gitlab.acme.co"])
    case .worst, .failed, .switching:
      Profile(
        name: Self.worstRoutes[0].name,
        kind: .forti(.init(
          host: "vpn-bkk-dc2-primary.remote-access.northwind-industries-holdings.example.com", port: 10443,
          login: .password(username: "bartholomew.fitzgerald@northwind-industries-holdings.example.com"),
          trustedCert: String(repeating: "9f8e7d6c5b4a3c2d", count: 4))),
        destinations: ["grafana.observability.prod.northwind-industries-holdings.example.com:3000", "10.11.219.9:22", "10.11.219.9:5432", "gitlab.example.com"])
    }
  }

  /// The output of the last client: a short connect, or one that kept retrying until the log was full.
  var log: [LogLine] {
    let lines: [String] = switch self {
    case .empty: []
    case .one: ["Connected to gateway."]
    case .demo: ["Connecting to vpn.acme.co:443", "Connected to gateway.", "Authenticated.", "Got address: 10.122.0.8", "Tunnel is up and running."]
    case .worst, .failed, .switching, .thousand:
      // The app keeps 500 lines. The newest is the one that says what went wrong.
      (1...498).map { "DEBUG:  ssl_read: \($0) retry, timeout 5 s, gateway vpn-bkk-dc2-primary.remote-access.northwind-industries-holdings.example.com:10443 (203.0.113.213)" }
        + ["", "ERROR:  " + Self.clientOutput]
    }
    return lines.enumerated().map { LogLine(id: $0.offset, text: $0.element) }
  }

  var general: GeneralPane {
    switch self {
    case .demo, .empty, .one, .thousand: GeneralPane(helper: .installed, opensAtLogin: true)
    case .worst:
      GeneralPane(helper: .outdated, opensAtLogin: false, loginNotice: "macOS didn't allow opening at login. Move Peony to Applications and try again.", globalShortcuts: true)
    case .failed, .switching:
      // What macOS said goes to the notice whole.
      GeneralPane(
        helper: .missing,
        helperNotice: "The command exited with a non-zero status. install: /Library/PrivilegedHelperTools/com.pungrumpy.peony.helper: Operation not permitted. "
          + "visudo: /private/etc/sudoers.d/peony: syntax error near line 1 <<<. The administrator user name or password was incorrect.",
        opensAtLogin: false)
    }
  }

  var agents: AgentsPane {
    let cli = self == .demo
      ? "/Applications/Peony.app/Contents/Helpers/peony"
      : "/Volumes/Northwind Engineering/Users/bartholomew.fitzgerald/Applications (managed)/Peony.app/Contents/Helpers/peony"
    let installed: [AgentSetup.Agent: Bool] = switch self {
    case .demo, .one, .thousand: [.claudeCode: true, .codex: false, .cursor: true]
    case .empty: [.claudeCode: false, .codex: false, .cursor: false]
    case .worst, .failed, .switching: [:]
    }
    return AgentsPane(
      isEnabled: .constant(self == .demo),
      rows: AgentSetup.Agent.allCases.map { .init(agent: $0, isInstalled: installed[$0], install: AgentSetup.install($0, cli: cli)) })
  }

  /// What was typed into the add sheet by the time Add was pressed.
  var newDraft: ProfileDraft {
    var draft = ProfileDraft()
    switch self {
    case .demo:
      draft.name = "Office"
      draft.forti.host = "vpn.acme.co"
      draft.fortiUsername = "alex"
      draft.secret = "secret"
    case .empty, .one, .thousand: break
    case .worst:
      draft = ProfileDraft(profile)
      draft.hosts = "grafana.observability.prod.northwind-industries-holdings.example.com:3000, [2001:db8::1]:99999"
    case .failed, .switching:
      draft.type = .openVPN
      draft.name = "client-export-northwind-industries-holdings-bartholomew.fitzgerald-2026-12-20"
      draft.openVPN.username = "bartholomew.fitzgerald@northwind-industries-holdings.example.com"
      draft.secret = "client\ndev tun\nremote vpn-bkk-dc2-primary.remote-access.northwind-industries-holdings.example.com 1194 udp\n"
        + "up /etc/openvpn/update-resolv-conf\n<ca>\n-----BEGIN CERTIFICATE-----\n"
        + (0..<40).map { _ in "MIIDSzCCAjOgAwIBAgIUVN4T0C2eQ8q1h0m5b3pXb0m9c5gwDQYJKoZIhvcNAQEL" }.joined(separator: "\n") + "\n</ca>\n"
    }
    return draft
  }

  static let demoRoutes = [
    Route(name: "Work", kind: .forti, endpoint: "vpn.acme.co"),
    Route(name: "Lab", kind: .netBird, endpoint: "netbird.acme.co"),
    Route(name: "Client", kind: .openConnect, endpoint: "connect.client.com"),
    Route(name: "Home", kind: .wireGuard, endpoint: "peony0"),
  ]

  static let worstRoutes = [
    Route(name: "Northwind Production – Bangkok DC2 (read-only, approved by security)", kind: .forti,
          endpoint: "vpn-bkk-dc2-primary.remote-access.northwind-industries-holdings.example.com:10443"),
    // The same name twice, and addresses that differ only in the middle.
    Route(name: "Staging", kind: .forti, endpoint: "vpn-playground.ap-southeast-1.northwind-industries.example.com:8443"),
    Route(name: "Staging", kind: .forti, endpoint: "vpn-playground.ap-southeast-7.northwind-industries.example.com:8443"),
    Route(name: "J", kind: .wireGuard, endpoint: "wg0"),
    Route(name: "ศูนย์ข้อมูลกรุงเทพฯ ที่ปรึกษาผู้ใหญ่ ชั้น ๒", kind: .forti, endpoint: "203.0.113.213:8443"),
    Route(name: "Đặng Thị Ngọc Hân", kind: .netBird, endpoint: "NetBird Cloud"),
    Route(name: "نور الهدى عبد الرحمن", kind: .openVPN, endpoint: "vpn.example.org"),
    Route(name: "👩🏽‍💻 Priya", kind: .openConnect, endpoint: "https://vpn.example.com/contractors/q3-launch?group=unresolved"),
    Route(name: "<b>Prod</b> &amp; **DR**", kind: .tailscale, endpoint: "Tailscale"),
    // An OpenVPN profile can hold no server.
    Route(name: "Benachrichtigungseinstellungen", kind: .openVPN, endpoint: ""),
    Route(name: "Line one\nLine two", kind: .wireGuard, endpoint: "peony0"),
    Route(name: "Disaster recovery", kind: .forti, endpoint: "vpn-dr.example.com"),
  ]

  /// The last line a client printed goes to the panel whole, however long it is.
  static let clientOutput = "RTNETLINK answers: wg-quick: `/opt/homebrew/etc/wireguard/peony0.conf' line 14: "
    + "Unable to parse endpoint: `vpn-bkk-dc2-primary.remote-access.northwind-industries-holdings.example.com:51820' "
    + "(nodename nor servname provided, or not known). Configuration parsing error; "
    + "route -q -n add -inet 10.11.0.0/16 -interface utun9 returned 1 after 5 retries, removing interface utun9 "
    + "and restoring DNS servers 10.11.0.53 10.11.0.54 for service `USB 10/100/1000 LAN'"

  /// Host checks made the way AppModel makes them, from the text a person typed.
  static func checks(_ hosts: [String], _ milliseconds: [Int?]) -> [DestinationStatus] {
    zip(hosts.compactMap(Probe.Target.init), milliseconds).map { target, ms in
      DestinationStatus(target: target, reachability: ms.map { .reachable(milliseconds: $0) } ?? .unreachable)
    }
  }
}

struct DatasetView: View {
  enum Surface: String, CaseIterable, Identifiable {
    case panel = "Panel", settings = "VPN", general = "General", agents = "Agents", add = "Add VPN", log = "Log"
    var id: Self { self }
  }

  let dataset: Dataset
  let surface: Surface

  var body: some View {
    switch surface {
    case .panel: PanelView(state: dataset.panel, actions: PanelActions()).tint(.blue)
    case .settings:
      ProfileForm(
        draft: .constant(ProfileDraft(dataset.profile, hasSavedSecret: true)), isNew: false, revealsAllProblems: true,
        missingTool: dataset == .demo ? nil : VPNType.forti.tool,
        status: .init(state: dataset.panel.connection, isLocked: false, setOn: { _ in }),
        deletion: .init(name: dataset.profile.name, isInUse: true, keychainContents: .password, perform: {}))
        .frame(width: 480, height: 820)
    case .general: dataset.general.frame(width: 480, height: 560)
    case .agents: dataset.agents.frame(width: 480, height: 440)
    case .add:
      AddVPNSheet(
        draft: .constant(dataset.newDraft), revealsAllProblems: dataset != .demo,
        missingTool: dataset == .demo ? nil : dataset.newDraft.type.tool,
        saveError: dataset == .worst ? "Couldn't save to the Keychain: The user name or passphrase you entered is not correct." : nil)
    case .log: LogView(lines: dataset.log).frame(width: 640, height: 420)
    }
  }
}

struct Gallery: View {
  @AppStorage("gallery.dataset") private var dataset = Dataset.demo
  @AppStorage("gallery.surface") private var surface = DatasetView.Surface.panel
  @AppStorage("gallery.rightToLeft") private var rightToLeft = false

  var body: some View {
    VStack(spacing: 0) {
      ScrollView([.vertical]) {
        DatasetView(dataset: dataset, surface: surface)
          .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
          .background(Color(nsColor: .windowBackgroundColor))
          .border(.separator)
          .padding(24)
          .frame(maxWidth: .infinity)
      }
      Divider()
      HStack {
        Picker("Surface", selection: $surface) { ForEach(DatasetView.Surface.allCases) { Text($0.rawValue).tag($0) } }
          .labelsHidden()
          .fixedSize()
        Picker("Data", selection: $dataset) { ForEach(Dataset.allCases) { Text($0.rawValue).tag($0) } }
          .labelsHidden()
        Toggle("RTL", isOn: $rightToLeft).toggleStyle(.checkbox).fixedSize()
      }
      .pickerStyle(.segmented)
      .padding(12)
    }
    .frame(minWidth: 1240, minHeight: 700)
  }

  static func run() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let window = NSWindow(
      contentRect: CGRect(x: 0, y: 0, width: 1240, height: 900), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    window.title = "Peony Gallery"
    window.contentView = NSHostingView(rootView: Gallery())
    window.isReleasedWhenClosed = false
    window.center()
    window.makeKeyAndOrderFront(nil)
    NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in exit(0) }
    app.activate()
    app.run()
    exit(0)
  }
}
