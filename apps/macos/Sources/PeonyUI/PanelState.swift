import Foundation
import PeonyCore

/// Everything the panel shows, as a plain value. The app builds it from live
/// state; snapshots build it by hand.
public struct PanelState: Equatable, Sendable {
  public var routes: [Route]
  /// The route that's up, coming up, going down, or just failed.
  public var activeRouteID: UUID?
  /// The route a switch is heading to while the active one goes down.
  public var nextRouteID: UUID?
  /// The VPN used last, which the panel's switch turns on.
  public var lastRouteID: UUID?
  public var connection: TunnelState
  /// When the active route came up, for the running timer.
  public var connectedSince: Date?
  /// Freezes the running timer at this moment. Snapshots set it so the image
  /// doesn't follow the clock. The app leaves it nil.
  public var timerPausedAt: Date?
  /// How long the switch took, as `Ready in 2.4 s`. Nil for a tunnel Peony adopted.
  public var readyIn: String?
  public var destinations: [DestinationStatus]

  public init(
    routes: [Route] = [],
    activeRouteID: UUID? = nil,
    nextRouteID: UUID? = nil,
    lastRouteID: UUID? = nil,
    connection: TunnelState = .off,
    connectedSince: Date? = nil,
    timerPausedAt: Date? = nil,
    readyIn: String? = nil,
    destinations: [DestinationStatus] = []
  ) {
    self.routes = routes
    self.activeRouteID = activeRouteID
    self.nextRouteID = nextRouteID
    self.lastRouteID = lastRouteID
    self.connection = connection
    self.connectedSince = connectedSince
    self.timerPausedAt = timerPausedAt
    self.readyIn = readyIn
    self.destinations = destinations
  }

  public var activeRoute: Route? {
    routes.first { $0.id == activeRouteID }
  }

  public var nextRoute: Route? {
    routes.first { $0.id == nextRouteID }
  }

  /// What the switch turns on: the VPN that just failed, else the one used last, else the first.
  public var preferredRoute: Route? {
    activeRoute ?? routes.first { $0.id == lastRouteID } ?? routes.first
  }

  public func state(of route: Route) -> TunnelState {
    route.id == activeRouteID ? connection : .off
  }

  public var isLive: Bool { connection.address != nil }
  public var isBusy: Bool { connection.isBusy }
}

/// One VPN, as the panel shows it.
public struct Route: Equatable, Identifiable, Sendable {
  public enum Kind: Equatable, Sendable { case forti, openConnect, wireGuard, openVPN, netBird, tailscale }

  public var id: UUID
  public var name: String
  public var kind: Kind
  /// Where it goes: a host, a URL's host, or an interface.
  public var endpoint: String

  public init(id: UUID = UUID(), name: String, kind: Kind, endpoint: String) {
    self.id = id
    self.name = name
    self.kind = kind
    self.endpoint = endpoint
  }

  public var symbol: String {
    switch kind {
    case .forti: "lock.shield.fill"
    case .openConnect: "network.badge.shield.half.filled"
    case .wireGuard: "bolt.horizontal.fill"
    case .openVPN: "key.horizontal.fill"
    case .netBird: "point.3.filled.connected.trianglepath.dotted"
    case .tailscale: "circle.grid.3x3.fill"
    }
  }
}

/// A host Peony checks once a route is up, so "connected" means "I can reach my stuff".
public struct DestinationStatus: Equatable, Sendable {
  public enum Reachability: Equatable, Sendable {
    case checking
    case reachable(milliseconds: Int)
    case unreachable
  }

  public var target: Probe.Target
  public var reachability: Reachability

  public init(target: Probe.Target, reachability: Reachability) {
    self.target = target
    self.reachability = reachability
  }
}

/// What the panel can ask the app to do.
public struct PanelActions {
  public var connect: (UUID) -> Void
  public var disconnect: () -> Void
  public var retry: () -> Void
  public var fix: (TunnelFailure.Fix) -> Void
  public var addVPN: () -> Void
  public var edit: (UUID) -> Void
  public var openSettings: () -> Void
  public var quit: () -> Void

  public init(
    connect: @escaping (UUID) -> Void = { _ in },
    disconnect: @escaping () -> Void = {},
    retry: @escaping () -> Void = {},
    fix: @escaping (TunnelFailure.Fix) -> Void = { _ in },
    addVPN: @escaping () -> Void = {},
    edit: @escaping (UUID) -> Void = { _ in },
    openSettings: @escaping () -> Void = {},
    quit: @escaping () -> Void = {}
  ) {
    self.connect = connect
    self.disconnect = disconnect
    self.retry = retry
    self.fix = fix
    self.addVPN = addVPN
    self.edit = edit
    self.openSettings = openSettings
    self.quit = quit
  }
}
