import AppKit
import SwiftUI

/// The menu bar panel, laid out like the system's Wi-Fi panel: a title with one switch, the VPNs
/// with their state in their own rows, and the app's commands at the foot.
public struct PanelView: View {
  let state: PanelState
  let actions: PanelActions

  public init(state: PanelState, actions: PanelActions) {
    self.state = state
    self.actions = actions
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if state.routes.isEmpty {
        Welcome(addVPN: actions.addVPN)
          .padding(.horizontal, Panel.margin)
          .padding(.bottom, 8)
      } else {
        Header(state: state, setOn: { $0 ? turnOn() : actions.disconnect() })
          .padding(.horizontal, Panel.margin)

        PanelDivider()
        if let failure = state.connection.failure {
          FailureNotice(failure: failure, name: state.activeRoute?.name ?? "VPN", actions: actions)
            .padding(.horizontal, Panel.margin)
            .padding(.top, 2)
          PanelDivider()
        }
        // Every VPN with a shortcut shows at once. Past that, half a row says there's more below.
        if state.routes.count > 9 {
          ScrollViewReader { list in
            ScrollView { routes }
              .frame(height: 9.5 * Panel.routeHeight)
              // Opens at the VPN in use, and follows a switch to one that's out of sight.
              .onAppear { if let routeInUse { list.scrollTo(routeInUse, anchor: .center) } }
              .onChange(of: routeInUse) { if let routeInUse { list.scrollTo(routeInUse) } }
          }
        } else {
          routes
        }

        if state.isLive, !state.destinations.isEmpty {
          // The panel grows to fit at once, so only a fade is left to animate.
          VStack(alignment: .leading, spacing: 0) {
            PanelDivider()
            HStack {
              SectionLabel(text: "Host checks")
              Spacer()
              if let readyIn = state.readyIn {
                Text(readyIn).font(.subheadline).foregroundStyle(Brand.muted)
              }
            }
            .padding(.horizontal, Panel.margin)
            .padding(.top, 2)
            .padding(.bottom, 4)
            if state.destinations.count > 4 {
              ScrollView { DestinationList(destinations: state.destinations) }.frame(height: 108)
            } else {
              DestinationList(destinations: state.destinations)
            }
          }
          .transition(.opacity.animation(.easeOut(duration: 0.15)))
        }
      }

      PanelDivider()
      CommandRow(title: "Settings…", action: actions.openSettings)
        .keyboardShortcut(",")
      CommandRow(title: "Quit Peony", action: actions.quit)
        .keyboardShortcut("q")
    }
    .padding(.top, 12)
    .padding(.bottom, Panel.rowInset)
    .frame(width: 320, alignment: .leading)
    // No background: the menu bar panel's window draws the system's own material.
  }

  private var routes: some View {
    let rows = Array(state.routes.enumerated())
    return VStack(spacing: 0) {
      // Always built, so ⌘1 to ⌘9 work wherever the list is scrolled to.
      ForEach(rows.prefix(9), id: \.element.id) { row(index: $0, route: $1) }
      LazyVStack(spacing: 0) {
        ForEach(rows.dropFirst(9), id: \.element.id) { row(index: $0, route: $1) }
      }
    }
  }

  private func row(index: Int, route: Route) -> some View {
    RouteRow(route: route, state: state.state(of: route), isNext: route.id == state.nextRouteID,
             shortcut: index < 9 ? index + 1 : nil, locked: state.isBusy,
             readyIn: state.readyIn, since: state.connectedSince, timerPausedAt: state.timerPausedAt,
             connect: { connect(route) }, edit: { actions.edit(route.id) })
  }

  private var routeInUse: UUID? { state.nextRouteID ?? state.activeRouteID }

  /// The switch picks up where you left off, as Wi-Fi's does.
  private func turnOn() {
    if let route = state.preferredRoute { connect(route) }
  }

  private func connect(_ route: Route) {
    if state.state(of: route).failure?.fix == .signInToNetBird {
      actions.fix(.signInToNetBird)
    } else {
      actions.connect(route.id)
    }
  }
}

/// The system panel's measures: text sits 14 points in, and a row's highlight 5.
private enum Panel {
  static let margin: CGFloat = 14
  static let rowInset: CGFloat = 5
  static let routeHeight: CGFloat = 38
  static let rowShape = RoundedRectangle(cornerRadius: 7, style: .continuous)
}

/// A hairline between sections, as wide as the text.
private struct PanelDivider: View {
  var body: some View {
    Divider()
      .padding(.horizontal, Panel.margin)
      .padding(.vertical, 6)
  }
}

/// A row that can be clicked: it fills under the pointer and darkens on press, at once, like a menu's.
private struct RowButtonStyle: ButtonStyle {
  let hovering: Bool

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .padding(.horizontal, Panel.margin - Panel.rowInset)
      .background(Panel.rowShape.fill(Color.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.08 : 0)))
      .contentShape(Rectangle())
      .padding(.horizontal, Panel.rowInset)
  }
}

// MARK: - Welcome

/// First run: one clear thing to do.
private struct Welcome: View {
  let addVPN: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Add your first VPN")
        .font(.headline)
      Text("FortiGate, AnyConnect, GlobalProtect, OpenVPN, WireGuard, NetBird or Tailscale. Peony keeps one on at a time and tells you when your servers are reachable.")
        .font(.body)
        .foregroundStyle(Brand.muted)
        .fixedSize(horizontal: false, vertical: true)
      Button("Add VPN…", action: addVPN)
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
        .padding(.top, 4)
    }
  }
}

// MARK: - Header

private struct Header: View {
  let state: PanelState
  let setOn: (Bool) -> Void

  var body: some View {
    HStack {
      Text("VPN")
        .font(.headline)
        .accessibilityAddTraits(.isHeader)
      Spacer()
      Toggle("VPN", isOn: Binding(get: { isOn }, set: setOn))
        .toggleStyle(.switch)
        .controlSize(.small)
        .labelsHidden()
        .keyboardShortcut(shortcut)
        .disabled(state.connection == .disconnecting)
        .help(hint)
        .accessibilityHint(hint)
    }
    .frame(height: 24)
  }

  /// A switch between VPNs is still on: the next one is coming up.
  private var isOn: Bool { state.connection.wantsOn || state.nextRoute != nil }

  private var shortcut: KeyboardShortcut? {
    switch state.connection {
    case .on: KeyboardShortcut("0")
    case .connecting: .cancelAction
    case .off, .disconnecting, .failed: nil
    }
  }

  private var hint: String {
    switch state.connection {
    case .on: "Disconnect from \(state.activeRoute?.name ?? "VPN")"
    case .connecting: "Stop connecting"
    case .disconnecting: ""
    case .off, .failed: state.preferredRoute.map { "Connect to \($0.name)" } ?? ""
    }
  }
}

/// What went wrong and the way out, above the list so it shows wherever the VPN is in it.
private struct FailureNotice: View {
  let failure: TunnelFailure
  let name: String
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.headline)
          .lineLimit(2)
        Text(failure.message)
          .font(.body)
          .foregroundStyle(Brand.muted)
          // A client's own output can run to pages. The VPN's page in Settings shows all of it.
          .lineLimit(4)
          .help(failure.message)
      }
      .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 8) {
        if let fix = failure.fix {
          Button(fix.title) { actions.fix(fix) }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
          if fix != .signInToNetBird {
            Button("Try Again", action: actions.retry)
          }
        } else {
          Button("Try Again", action: actions.retry)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.bottom, 4)
  }

  private var title: String {
    if failure.fix == .signInToNetBird { return "Sign in to \(name)" }
    return failure.wasConnected ? "Disconnected from \(name)" : "Couldn't connect to \(name)"
  }
}

// MARK: - Routes

private struct RouteRow: View {
  let route: Route
  let state: TunnelState
  let isNext: Bool
  let shortcut: Int?
  let locked: Bool
  let readyIn: String?
  let since: Date?
  let timerPausedAt: Date?
  let connect: () -> Void
  let edit: () -> Void

  @State private var hovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: connect) {
      HStack(spacing: 8) {
        // Filled with the accent once this is the one that's on, as the system fills a joined network's.
        Image(systemName: route.symbol)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
          .frame(width: 26, height: 26)
          .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: Circle())

        VStack(alignment: .leading, spacing: 0) {
          Text(route.name)
            .font(.body)
          detail
            .font(.subheadline)
            .foregroundStyle(Brand.muted)
        }
        .lineLimit(1)

        Spacer(minLength: 8)
        trailing
      }
      .opacity(isUnavailable ? 0.5 : 1)
      .animation(reduceMotion ? nil : Motion.standard, value: isUnavailable)
      .frame(height: Panel.routeHeight)
    }
    .buttonStyle(RowButtonStyle(hovering: hovering && canConnect))
    .disabled(!canConnect)
    .onHover { hovering = $0 }
    .keyboardShortcut(shortcut.map { KeyboardShortcut(KeyEquivalent(Character(String($0)))) })
    .contextMenu {
      if let address = state.address, !address.isEmpty {
        Button("Copy IP Address") {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(address, forType: .string)
        }
      }
      Button("Edit VPN…", action: edit)
    }
    .help(tooltip)
    .accessibilityLabel("\(route.name), \(accessibilityStatus)")
    .accessibilityHint(accessibilityHint)
  }

  /// Everything the row may have cut short.
  private var tooltip: String {
    [route.name, route.endpoint, state.address, isOn ? readyIn : nil]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: "\n")
  }

  private var isOn: Bool { state.address != nil }
  private var canConnect: Bool { !locked && !isOn }

  /// The panel is busy with another row, so this one can't be picked until it's done.
  private var isUnavailable: Bool { locked && !isNext && state == .off }

  /// Where the VPN goes, or what it's doing while it's the one in use. Always words, never colour alone.
  @ViewBuilder private var detail: some View {
    switch state {
    case .on(let address):
      let status = address.isEmpty ? "Connected" : "Connected · \(address)"
      // The address is there to be read, so the timer goes first when both don't fit.
      ViewThatFits(in: .horizontal) {
        if let since {
          // One text, so it keeps its order in a right-to-left layout.
          Text("\(status) · \(Text(timerInterval: since...Date.distantFuture, pauseTime: timerPausedAt, countsDown: false))")
        }
        Text(status).truncationMode(.middle)
      }
      .monospacedDigit()
    case .connecting: Text("Connecting…")
    case .disconnecting: Text("Disconnecting…")
    case .failed(let failure) where failure.fix == .signInToNetBird: Text("Sign-in required")
    case .failed(let failure):
      Text("\(Text(Image(systemName: "exclamationmark.triangle.fill")).foregroundStyle(.orange)) \(failure.wasConnected ? "Connection dropped" : "Couldn't connect")")
    case .off where isNext: Text("Connecting next…")
    // An OpenVPN config can leave it out, and then the name stands alone.
    case .off where route.endpoint.isEmpty: EmptyView()
    case .off: Text(route.endpoint).truncationMode(.middle)
    }
  }

  @ViewBuilder private var trailing: some View {
    if state.isBusy {
      ProgressView().controlSize(.small)
    } else if hovering, canConnect, let shortcut {
      // Only under the pointer, so a resting list is names and addresses.
      Text("⌘\(shortcut)").font(.subheadline).foregroundStyle(Brand.muted)
    }
  }

  private var accessibilityHint: String {
    if state.failure?.fix == .signInToNetBird { return "Opens your browser to sign in" }
    return canConnect ? "Connects to \(route.name)" : ""
  }

  private var accessibilityStatus: String {
    if isNext, state == .off { return "next" }
    return switch state {
    case .on(let address): "connected, \(address)"
    case .connecting: "connecting"
    case .disconnecting: "disconnecting"
    case .failed(let failure) where failure.fix == .signInToNetBird: "sign-in required"
    case .failed(let failure): failure.wasConnected ? "dropped" : "failed"
    case .off: "off"
    }
  }
}

/// One of the app's commands, as a row at the foot of the panel.
private struct CommandRow: View {
  let title: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.body)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 24)
    }
    .buttonStyle(RowButtonStyle(hovering: hovering))
    .onHover { hovering = $0 }
  }
}

// MARK: - Destinations

private struct DestinationList: View {
  let destinations: [DestinationStatus]

  var body: some View {
    // By position: the same host can be there twice, on two ports or typed twice.
    ForEach(Array(destinations.enumerated()), id: \.offset) { _, destination in
      HStack {
        Text(destination.target.label)
          .lineLimit(1)
          .truncationMode(.middle)
          .help(destination.target.label)
        Spacer()
        reachability(destination.reachability)
          .monospacedDigit()
      }
      .font(.body)
      .frame(height: 24)
      .padding(.horizontal, Panel.margin)
    }
  }

  @ViewBuilder private func reachability(_ value: DestinationStatus.Reachability) -> some View {
    switch value {
    case .checking:
      Text("Checking…").foregroundStyle(Brand.muted)
    case .reachable(let ms):
      Text("\(ms) ms").foregroundStyle(Brand.muted)
    case .unreachable:
      // The colour is on the symbol only: the system's orange is too light to read as text.
      HStack(spacing: 4) {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
        Text("Unreachable")
      }
    }
  }
}
