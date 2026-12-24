/// Decides what a daemon's answers mean for a tunnel that shows on, after something that may have ended it.
/// One value is one run of looks. The caller asks the daemon, passes in the answer, and does what it's told.
public struct DaemonFollow: Equatable, Sendable {
  public enum Verdict: Equatable, Sendable {
    /// The tunnel is on. Stop looking.
    case on
    /// The daemon signed the person out.
    case needsLogin
    /// The tunnel is gone.
    case off
    /// Nothing says the tunnel is gone. Stop looking, and leave it as it shows.
    case unknown
    case lookAgain(after: Duration)
  }

  /// After an interface change. "off" is final. No answer isn't, because a daemon that restarts is silent
  /// for a moment.
  public static let whileAwake = Self(offIsFinal: true, looksToSpare: 10)
  /// After a wake. NetBird turns itself off for the sleep and back on after it. It was seen to stay off for
  /// 5 s, with the network already up.
  public static let afterWake = Self(offIsFinal: false, looksToSpare: 30)

  private let offIsFinal: Bool
  /// How many more answers may say nothing new. "connecting" isn't one of them: the daemon is bringing the
  /// tunnel back by itself, and without a network that has no end.
  private var looksToSpare: Int
  private var looks = 0
  private var lastAnswer: DaemonStatus.Phase?

  private init(offIsFinal: Bool, looksToSpare: Int) {
    self.offIsFinal = offIsFinal
    self.looksToSpare = looksToSpare
  }

  /// `phase` is nil when the daemon didn't answer.
  public mutating func verdict(for phase: DaemonStatus.Phase?, macIsAsleep: Bool) -> Verdict {
    looks += 1
    lastAnswer = phase ?? lastAnswer
    switch phase {
    case .connected: return .on
    case .needsLogin: return .needsLogin
    case _ where macIsAsleep: return .unknown // The wake starts a new run.
    case .off where offIsFinal: return .off
    case .connecting: break
    case .off, nil:
      looksToSpare -= 1
      if looksToSpare == 0 { return lastAnswer == .off ? .off : .unknown }
    }
    // Each look starts a process, and a daemon can be offline for hours.
    return .lookAgain(after: looks <= 30 ? .seconds(1) : .seconds(5))
  }
}
