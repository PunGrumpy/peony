import SwiftUI

/// The menu bar panel: what's happening (the hero), where to go (routes),
/// and whether it worked (destinations).
public struct PanelView: View {
  let state: PanelState
  let actions: PanelActions

  public init(state: PanelState, actions: PanelActions) {
    self.state = state
    self.actions = actions
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Wordmark(connection: state.connection)
        Spacer()
        IconButton(symbol: "gearshape", help: "Settings", action: actions.openSettings)
          .keyboardShortcut(",")
      }
      .padding(.bottom, 10)

      if state.routes.isEmpty {
        Welcome(addVPN: actions.addVPN)
      } else {
        Hero(state: state, actions: actions)
          .padding(.bottom, 14)

        HStack {
          SectionLabel(text: "VPNs")
          Spacer()
          if state.isLive, let readyIn = state.readyIn {
            Text(readyIn).font(Typeface.caption).foregroundStyle(Brand.muted)
          }
        }
        .padding(.bottom, 6)
        Well {
          if state.routes.count > 6 {
            ScrollView { routes }.frame(height: 270)
          } else {
            routes
          }
          WellDivider()
          AddRow(action: actions.addVPN)
        }

        if state.isLive, !state.destinations.isEmpty {
          // The panel grows to fit at once, so only a fade is left to animate.
          VStack(alignment: .leading, spacing: 6) {
            SectionLabel(text: "Host checks")
            if state.destinations.count > 4 {
              ScrollView { DestinationList(destinations: state.destinations) }.frame(height: 122)
            } else {
              DestinationList(destinations: state.destinations)
            }
          }
          .padding(.top, 14)
          .transition(.opacity.animation(.easeOut(duration: 0.15)))
        }
      }

      Footer(opensAtLogin: state.opensAtLogin, actions: actions)
        .padding(.top, 12)
    }
    .padding(14)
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

// MARK: - Wordmark

private struct Wordmark: View {
  let connection: TunnelState
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 7) {
      mark
        .frame(width: 18, height: 18)
      Text("Peony")
        .font(.system(size: 14, weight: .semibold))
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var mark: some View {
    switch connection {
    case .on:
      PeonyMark(color: Brand.rose)
    case .connecting where !reduceMotion:
      // About once a second: fast enough to read as work, too slow to nag.
      PhaseAnimator([0.35, 0.8]) { faint in
        PeonyMark(filled: 1, color: Brand.ink, innerColor: Brand.rose, faint: faint)
      } animation: { _ in .easeInOut(duration: 0.8) }
    case .connecting:
      PeonyMark(filled: 1, color: Brand.ink, innerColor: Brand.rose)
    case .off, .disconnecting, .failed:
      PeonyMark(color: Brand.ink)
    }
  }
}


// MARK: - Welcome

/// First run: one clear thing to do.
private struct Welcome: View {
  let addVPN: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Add your first VPN")
        .font(.title3.weight(.semibold))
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
    VStack(alignment: .leading, spacing: 4) {
      Text(headline)
        .font(.system(size: 18, weight: .semibold))
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      detail
        .font(Typeface.body)
        .frame(minHeight: 26, alignment: .leading)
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
        Spacer(minLength: 0)
        PillButton(title: "Disconnect", style: .quiet, action: actions.disconnect)
          .keyboardShortcut("0")
          .fixedSize()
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
      HStack(spacing: 10) {
        Text("Setting up the connection…")
          .foregroundStyle(Brand.muted)
        Spacer()
        PillButton(title: "Cancel", style: .quiet, action: actions.disconnect)
          .keyboardShortcut(.cancelAction)
      }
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
      HStack(spacing: 10) {
        Image(systemName: route.symbol)
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(isActive ? Color.white : Brand.ink.opacity(0.75))
          .frame(width: 30, height: 30)
          .background(isActive ? Brand.rose : Brand.hairline, in: Circle())

        VStack(alignment: .leading, spacing: 1) {
          Text(route.name)
            .font(Typeface.bodyEmphasis)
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
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .background {
        if isActive || isNext {
          WellRow.shape.fill(Brand.surface)
            .shadow(color: .black.opacity(0.06), radius: 2, y: 1)
        } else {
          WellRow.shape.fill(Brand.ink.opacity(hovering && !locked ? 0.07 : 0))
        }
      }
    }
    .buttonStyle(PressableStyle())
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

private struct AddRow: View {
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: "plus")
          .font(.system(size: 11, weight: .semibold))
          .frame(width: 30, height: 20)
        Text("Add VPN")
          .font(Typeface.body)
        Spacer()
        Text("⌘N").font(Typeface.caption).foregroundStyle(Brand.muted)
      }
      .foregroundStyle(hovering ? Brand.ink : Brand.muted)
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(WellRow.shape.fill(Brand.ink.opacity(hovering ? 0.04 : 0)))
    }
    .buttonStyle(PressableStyle())
    .onHover { hovering = $0 }
    .keyboardShortcut("n")
  }
}

// MARK: - Destinations

private struct DestinationList: View {
  let destinations: [DestinationStatus]

  var body: some View {
    Well {
      ForEach(Array(destinations.enumerated()), id: \.element.id) { index, destination in
        if index > 0 { WellDivider() }
        HStack {
          Text(destination.host)
            .lineLimit(1)
            .truncationMode(.middle)
          Spacer()
          reachability(destination.reachability)
            .monospacedDigit()
        }
        .font(Typeface.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
      }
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

// MARK: - Footer

private struct Footer: View {
  let opensAtLogin: Bool
  let actions: PanelActions

  var body: some View {
    HStack(spacing: 14) {
      FooterButton { actions.setOpensAtLogin(!opensAtLogin) } label: {
        HStack(spacing: 7) {
          MiniSwitch(isOn: opensAtLogin)
          Text("Open at login")
        }
      }
      .accessibilityAddTraits(.isToggle)
      .accessibilityValue(opensAtLogin ? "On" : "Off")
      Spacer()
      FooterButton(action: actions.showLog) { Text("Log") }
        .keyboardShortcut("l")
      FooterButton(action: actions.quit) { Text("Quit") }
        .keyboardShortcut("q")
    }
    .buttonStyle(PressableStyle())
    .font(Typeface.caption)
    .padding(.top, 12)
    // The rule runs edge to edge, so the footer reads as the panel's floor, not another section.
    .overlay(alignment: .top) {
      Rectangle().fill(Brand.hairline).frame(height: 1).padding(.horizontal, -14)
    }
  }
}

/// A footer control that takes clicks well past its words, and darkens them under the pointer.
private struct FooterButton<Label: View>: View {
  let action: () -> Void
  @ViewBuilder let label: Label
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      label
        .foregroundStyle(hovering ? Brand.ink : Brand.muted)
        // The padding grows the click area to at least 22 by 28 points; the negative padding
        // below hands the space back, so the footer keeps its height.
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }
    .onHover { hovering = $0 }
    .padding(.horizontal, -6)
    .padding(.vertical, -5)
  }
}

/// A switch drawn in SwiftUI rather than AppKit, so it takes Peony's rose and renders in snapshots.
private struct MiniSwitch: View {
  let isOn: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Capsule()
      .fill(isOn ? AnyShapeStyle(Brand.rose) : AnyShapeStyle(Brand.ink.opacity(0.16)))
      .frame(width: 22, height: 13)
      // The off fill is too faint to find on paper, so an edge marks the control.
      .overlay {
        Capsule().strokeBorder(Brand.muted, lineWidth: 1).opacity(isOn ? 0 : 1)
      }
      .overlay(alignment: isOn ? .trailing : .leading) {
        Circle()
          .fill(.white)
          .shadow(color: .black.opacity(0.18), radius: 1, y: 0.5)
          .padding(1.5)
      }
      .animation(reduceMotion ? nil : Motion.standard, value: isOn)
      .accessibilityHidden(true)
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

private struct IconButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 13))
        .foregroundStyle(hovering ? Brand.ink : Brand.muted)
        .frame(width: 24, height: 24)
        .background(Circle().fill(Brand.ink.opacity(hovering ? 0.06 : 0)))
    }
    .buttonStyle(PressableStyle())
    .onHover { hovering = $0 }
    .help(help)
    .accessibilityLabel(help)
  }
}
