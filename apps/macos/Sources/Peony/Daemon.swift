import Foundation
import PeonyCore

/// `Tools.find` for tools only the app runs. The root helper shares `Tools`, so a client
/// that lives inside a Mac app is looked up here, where the helper never sees it.
enum AppTools {
  private static let bundled = ["tailscale": "/Applications/Tailscale.app/Contents/MacOS/Tailscale"]

  #if DEBUG
  /// A folder of stand-in clients for `scripts/e2e.sh`. It only exists in debug builds. With it set the
  /// folder is the whole world: falling back to a real client would let a test run `tailscale down`.
  private static let standIns = ProcessInfo.processInfo.environment["PEONY_TOOLS_DIR"]
  #endif

  static func find(_ name: String) -> String? {
    #if DEBUG
    if let dir = standIns {
      let path = "\(dir)/\(name)"
      return FileManager.default.isExecutableFile(atPath: path) ? path : nil
    }
    #endif
    return Tools.find(name) ?? bundled[name].flatMap { FileManager.default.isExecutableFile(atPath: $0) ? $0 : nil }
  }

  /// Where to run a client from, even when it isn't installed, so the launch fails instead of
  /// quietly running something else.
  static func executable(_ name: String) -> String {
    #if DEBUG
    if let dir = standIns { return "\(dir)/\(name)" }
    #endif
    return find(name) ?? "/opt/homebrew/bin/\(name)"
  }
}

/// A VPN whose own background service holds the tunnel. Peony asks its command-line client to
/// start and stop it and reads its status, so none of it goes through the root helper.
struct Daemon {
  var tool: String
  var parse: (Data) throws -> DaemonStatus

  static let netBird = Daemon(tool: "netbird", parse: { try DaemonStatus(netBird: $0) })
  static let tailscale = Daemon(tool: "tailscale", parse: { try DaemonStatus(tailscale: $0) })

  var executable: String { AppTools.executable(tool) }

  /// How long a client gets to answer before Peony moves on without it. A healthy status
  /// takes under 0.1 s; five seconds leaves room for a loaded Mac.
  static let answerTimeout: Duration = .seconds(5)

  /// Nil when the client isn't there or the service doesn't answer in time.
  func status() async -> DaemonStatus? {
    guard let result = try? await Command.run(executable, arguments: ["status", "--json"], timeout: Self.answerTimeout)
    else { return nil }
    return try? parse(result.output)
  }
}

extension Profile.Kind {
  var daemon: Daemon? {
    switch self {
    case .netBird: .netBird
    case .tailscale: .tailscale
    case .forti, .openConnect, .wireGuard, .openVPN: nil
    }
  }
}
