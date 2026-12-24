import Foundation

public enum TunnelState: Equatable, Sendable {
  case off
  case connecting
  case disconnecting
  case on(address: String)
  case failed(TunnelFailure)

  /// Whether this tunnel is up, or on its way up.
  public var wantsOn: Bool {
    switch self {
    case .connecting, .on: true
    case .off, .disconnecting, .failed: false
    }
  }

  public var isBusy: Bool {
    switch self {
    case .connecting, .disconnecting: true
    case .off, .on, .failed: false
    }
  }

  public var address: String? {
    if case .on(let address) = self { address } else { nil }
  }

  public var failure: TunnelFailure? {
    if case .failed(let failure) = self { failure } else { nil }
  }
}

public struct TunnelFailure: Equatable, Sendable {
  public static let netBirdSignIn = TunnelFailure(
    message: "NetBird needs to verify your account. Select Sign In to continue in your browser.",
    fix: .signInToNetBird)
  /// Also after a logout from a terminal or a peer the server removed, so it doesn't say the sign-in expired.
  public static let netBirdSignedOut = TunnelFailure(
    message: "NetBird signed you out. Select Sign In to continue in your browser.",
    fix: .signInToNetBird, wasConnected: true)

  public var message: String
  /// The one thing most likely to fix it, offered as the primary button.
  public var fix: Fix?
  /// The tunnel was up when this happened.
  public var wasConnected: Bool

  public init(message: String, fix: Fix? = nil, wasConnected: Bool = false) {
    self.message = message
    self.fix = fix
    self.wasConnected = wasConnected
  }

  public enum Fix: Equatable, Sendable {
    /// Peony's root helper is missing or out of date.
    case installHelper
    /// A Homebrew formula is missing; `command` installs it.
    case installTool(name: String, command: String)
    /// The server's certificate isn't trusted; offer to trust this pin.
    case trustCertificate(pin: String)
    /// Something in the profile needs changing.
    case editProfile
    case signInToNetBird

    public var title: String {
      switch self {
      case .installHelper: "Install Helper…"
      case .installTool(let name, _): "Install \(name)…"
      case .trustCertificate: "Trust This Server…"
      case .editProfile: "Edit VPN…"
      case .signInToNetBird: "Sign In"
      }
    }
  }
}
