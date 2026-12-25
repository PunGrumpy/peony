import Foundation

/// The parts of a VPN daemon's `status --json` that Peony cares about.
public struct DaemonStatus: Equatable, Sendable {
  public enum Phase: Sendable {
    case connected
    /// On its way up, or coming back by itself after it lost the connection.
    case connecting
    /// Nobody is signed in, or an admin hasn't approved this device yet, so bringing it up would hang.
    case needsLogin
    case off
  }

  public var phase: Phase
  /// The peer address without its prefix length, e.g. `100.64.8.171`.
  public var address: String?

  public var isConnected: Bool { phase == .connected }
  public var needsLogin: Bool { phase == .needsLogin }

  public init(phase: Phase, address: String?) {
    self.phase = phase
    self.address = address
  }

  /// `netbird status --json`. NetBird still says "Connected" for a moment after it loses its server, so
  /// that alone isn't on. "SessionExpired" is how it says "NeedsLogin" the first time it's asked.
  public init(netBird json: Data) throws {
    let raw = try JSONDecoder().decode(NetBirdRaw.self, from: json)
    phase = if raw.management.connected {
      .connected
    } else {
      switch raw.daemonStatus {
      case "NeedsLogin", "SessionExpired": .needsLogin
      case "Connecting", "Connected": .connecting
      default: .off
      }
    }
    let ip = raw.netbirdIp?.split(separator: "/").first.map(String.init)
    address = ip?.isEmpty == false ? ip : nil
  }

  /// `tailscale status --json`. Tailscale keeps its addresses while stopped, so only a running one has an address.
  public init(tailscale json: Data) throws {
    let raw = try JSONDecoder().decode(TailscaleRaw.self, from: json)
    phase = switch raw.backendState {
    case "Running": .connected
    case "NeedsLogin", "NeedsMachineAuth": .needsLogin
    default: .off
    }
    address = phase == .connected ? raw.selfNode?.tailscaleIPs?.first { !$0.contains(":") } : nil
  }

  private struct NetBirdRaw: Decodable {
    struct Management: Decodable { var connected: Bool }
    var management: Management
    /// Older versions leave it out.
    var daemonStatus: String?
    var netbirdIp: String?
  }

  private struct TailscaleRaw: Decodable {
    struct Node: Decodable {
      var tailscaleIPs: [String]?

      enum CodingKeys: String, CodingKey { case tailscaleIPs = "TailscaleIPs" }
    }

    var backendState: String
    var selfNode: Node?

    enum CodingKeys: String, CodingKey {
      case backendState = "BackendState"
      case selfNode = "Self"
    }
  }
}
