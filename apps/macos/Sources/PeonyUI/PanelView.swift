import SwiftUI

/// The menu bar panel, laid out like the system's own: a title that says what's happening, flat
/// rows under section names, hairlines between sections, and the app's commands as rows at the foot.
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
        Hero(state: state, actions: actions)
          .padding(.horizontal, Panel.margin)
          .padding(.bottom, 4)

        PanelDivider()
        HStack {
          SectionLabel(text: "VPNs")
          Spacer()
          if state.isLive, let readyIn = state.readyIn {
            Text(readyIn).font(Typeface.caption).foregroundStyle(Brand.muted)
          }
        }
        .padding(.horizontal, Panel.margin)
        .padding(.top, 2)
        .padding(.bottom, 4)
        if state.routes.count > 6 {
          ScrollView { routes }.frame(height: 250)
        } else {
          routes
        }

        if state.isLive, !state.destinations.isEmpty {
          // The panel grows to fit at once, so only a fade is left to animate.
          VStack(alignment: .leading, spacing: 0) {
            PanelDivider()
            SectionLabel(text: "Host checks")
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
      if !state.routes.isEmpty {
        CommandRow(title: "Add VPN…", shortcut: "⌘N", action: actions.addVPN)
          .keyboardShortcut("n")
      }
      CommandRow(title: "Settings…", shortcut: "⌘,", action: actions.openSettings)
        .keyboardShortcut(",")
      CommandRow(title: "Show Log", shortcut: "⌘L", action: actions.showLog)
        .keyboardShortcut("l")
      CommandRow(title: "Quit Peony", shortcut: "⌘Q", action: actions.quit)
        .keyboardShortcut("q")
    }
    .padding(.top, 12)
    .padding(.bottom, Panel.rowInset)
    .frame(width: 320, alignment: .leading)
    .background(Brand.paper.opacity(0.45))
    .background(.regularMaterial)
    .foregroundStyle(Brand.ink)
  }

  private var routes: some View {
    VStack(spacing: 0) {
      ForEach(Array(state.routes.enumerated()), id: \.element.id) { index, route in
        RouteRow(route: route, state: state.state(of: route), isNext: route.id == state.nextRouteID,
                 shortcut: index < 9 ? index + 1 : nil, locked: state.isBusy,
                 connect: {
                   if state.state(of: route).failure?.fix == .signInToNetBird {
                     actions.fix(.signInToNetBird)
                   } else {
                     actions.connect(route.id)
                   }
                 })
      }
    }
  }
}

/// The system panel's measures: text sits 14 points in, and a row's highlight 5.
private enum Panel {
  static let margin: CGFloat = 14
  static let rowInset: CGFloat = 5
  static let rowShape = RoundedRectangle(cornerRadius: 7, style: .continuous)
}

/// A hairline between sections, as wide as the text.
private struct PanelDivider: View {
  var body: some View {
    Rectangle()
      .fill(Brand.hairline)
      .frame(height: 1)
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
      .background(Panel.rowShape.fill(Brand.ink.opacity(configuration.isPressed ? 0.12 : hovering ? 0.07 : 0)))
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
        .font(Typeface.headline)
      Text("FortiGate, AnyConnect, GlobalProtect, OpenVPN, WireGuard, NetBird or Tailscale. Peony keeps one on at a time and tells you when your servers are reachable.")
        .font(Typeface.body)
        .foregroundStyle(Brand.muted)
        .fixedSize(horizontal: false, vertical: true)
      PillButton(title: "Add VPN", style: .primary, action: addVPN)
        .keyboardShortcut(.defaultAction)
        .padding(.top, 4)
    }
  }
}

// MARK: - Hero

private struct Hero: View {
  let state: PanelState
  let actions: PanelActions
  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      // The title row holds the one control, where the system's panels keep their switch.
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(headline)
          .font(Typeface.headline)
          .lineLimit(2)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        switch state.connection {
        case .on:
          PillButton(title: "Disconnect", style: .quiet, action: actions.disconnect)
            .keyboardShortcut("0")
            .fixedSize()
        case .connecting:
          PillButton(title: "Cancel", style: .quiet, action: actions.disconnect)
            .keyboardShortcut(.cancelAction)
            .fixedSize()
        case .off, .disconnecting, .failed:
          EmptyView()
        }
      }
      // As tall as the button in every state, so the list below stays put.
      .frame(minHeight: 24)
      detail
        .font(Typeface.body)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var name: String { state.activeRoute?.name ?? "VPN" }

  private var headline: String {
    switch state.connection {
    case .connecting: "Connecting to \(name)"
    case .disconnecting: state.nextRoute.map { "Switching to \($0.name)" } ?? "Disconnecting"
    case .on: "Connected to \(name)"
    case .failed(let failure) where failure.fix == .signInToNetBird: "Sign in to \(name)"
    case .failed(let failure): failure.wasConnected ? "Disconnected from \(name)" : "Couldn't connect to \(name)"
    case .off: "Not connected"
    }
  }

  @ViewBuilder private var detail: some View {
    switch state.connection {
    case .on(let address):
      HStack(spacing: 6) {
        LiveDot()
        Text(address.isEmpty ? "Online" : address)
          .textSelection(.enabled)
          .lineLimit(1)
          .truncationMode(.middle)
        if let since = state.connectedSince {
          Text("·").foregroundStyle(Brand.muted)
          Text(timerInterval: since...Date.distantFuture, pauseTime: state.timerPausedAt, countsDown: false)
            .foregroundStyle(Brand.muted)
            .lineLimit(1)
        }
      }
      .monospacedDigit()
    case .failed(let failure):
      VStack(alignment: .leading, spacing: 10) {
        Text(failure.message)
          .font(Typeface.body)
          .foregroundStyle(Brand.muted)
          .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 8) {
          if let fix = failure.fix {
            PillButton(title: fix.title, style: .primary) { actions.fix(fix) }
              .keyboardShortcut(.defaultAction)
            PillButton(title: "Try again", style: .quiet, action: actions.retry)
          } else {
            PillButton(title: "Try again", style: .primary, action: actions.retry)
              .keyboardShortcut(.defaultAction)
          }
        }
      }
    case .connecting:
      Text("Setting up the connection…")
        .foregroundStyle(Brand.muted)
    case .disconnecting:
      Text("Disconnecting from \(name)…")
        .lineLimit(1)
        .foregroundStyle(Brand.muted)
    case .off:
      Text("Choose a VPN to connect.")
        .foregroundStyle(Brand.muted)
    }
  }
}

private struct LiveDot: View {
  var body: some View {
    Circle()
      .fill(Brand.rose)
      .frame(width: 7, height: 7)
      .accessibilityHidden(true)
  }
}

// MARK: - Routes

private struct RouteRow: View {
  let route: Route
  let state: TunnelState
  let isNext: Bool
  let shortcut: Int?
  let locked: Bool
  let connect: () -> Void

  @State private var hovering = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button(action: connect) {
      HStack(spacing: 8) {
        // Filled with the accent when this is the one that's on, as the system fills a joined network's.
        Image(systemName: route.symbol)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(isActive ? Color.white : Brand.ink.opacity(0.75))
          .frame(width: 26, height: 26)
          .background(isActive ? Brand.rose : Brand.hairline, in: Circle())

        VStack(alignment: .leading, spacing: 0) {
          Text(route.name)
            .font(Typeface.body)
            .lineLimit(1)
          Text(route.endpoint)
            .font(Typeface.caption)
            .foregroundStyle(Brand.muted)
            .lineLimit(1)
            .truncationMode(.middle)
        }

        Spacer(minLength: 8)
        tag.fixedSize()
      }
      .opacity(isUnavailable ? 0.5 : 1)
      .animation(reduceMotion ? nil : Motion.standard, value: isUnavailable)
      .padding(.vertical, 4)
    }
    .buttonStyle(RowButtonStyle(hovering: hovering && !locked && !isActive))
    .disabled(locked || state.address != nil)
    .onHover { hovering = $0 }
    .modifier(ShortcutModifier(number: shortcut))
    .accessibilityLabel("\(route.name), \(accessibilityStatus)")
    .accessibilityHint(accessibilityHint)
  }

  private var isActive: Bool { state.wantsOn }

  private var accessibilityHint: String {
    if state.failure?.fix == .signInToNetBird { return "Opens your browser to sign in" }
    return locked || isActive ? "" : "Connects to \(route.name)"
  }

  /// The panel is busy with another row, so this one can't be picked until it's done.
  private var isUnavailable: Bool { locked && !isActive && !isNext && state == .off }

  @ViewBuilder private var tag: some View {
    switch state {
    case .on:
      Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(Brand.rose)
    case .connecting: Tag(text: "Joining", color: Brand.muted)
    case .disconnecting: Tag(text: "Leaving", color: Brand.muted)
    case .failed(let failure) where failure.fix == .signInToNetBird:
      Tag(text: "Sign In", color: Brand.muted)
    case .failed(let failure): Tag(text: failure.wasConnected ? "Dropped" : "Failed", color: Brand.warning)
    case .off where isNext: Tag(text: "Next", color: Brand.muted)
    case .off:
      if let shortcut, !isUnavailable {
        Text("⌘\(shortcut)").font(Typeface.caption).foregroundStyle(Brand.muted)
      }
    }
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

private struct ShortcutModifier: ViewModifier {
  let number: Int?

  func body(content: Content) -> some View {
    if let number {
      content.keyboardShortcut(KeyEquivalent(Character(String(number))))
    } else {
      content
    }
  }
}

private struct Tag: View {
  let text: String
  let color: Color

  var body: some View {
    Text(text)
      .font(Typeface.caption.weight(.medium))
      .foregroundStyle(color)
  }
}

/// One of the app's commands, as a row at the foot of the panel with its shortcut beside it.
private struct CommandRow: View {
  let title: String
  let shortcut: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      HStack {
        Text(title)
        Spacer()
        Text(shortcut).foregroundStyle(Brand.muted)
      }
      .font(Typeface.body)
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
      .font(Typeface.body)
      .frame(height: 24)
      .padding(.horizontal, Panel.margin)
    }
  }

  @ViewBuilder private func reachability(_ value: DestinationStatus.Reachability) -> some View {
    switch value {
    case .checking:
      Text("checking…").foregroundStyle(Brand.muted)
    case .reachable(let ms):
      HStack(spacing: 6) {
        LiveDot()
        Text("\(ms) ms")
      }
    case .unreachable:
      Text("unreachable").foregroundStyle(Brand.warning)
    }
  }
}

// MARK: - Controls

struct PillButton: View {
  enum Style { case primary, quiet }

  let title: String
  let style: Style
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(Typeface.caption.weight(.medium))
        .padding(.horizontal, 11)
        .padding(.vertical, 5)
        .foregroundStyle(style == .primary ? Brand.paper : Brand.ink)
        .background(
          Capsule().fill(style == .primary ? AnyShapeStyle(Brand.ink) : AnyShapeStyle(Brand.chip))
        )
    }
    .buttonStyle(PressableStyle())
  }
}
