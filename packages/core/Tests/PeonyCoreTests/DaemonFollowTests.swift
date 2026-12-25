import Testing
@testable import PeonyCore

struct DaemonFollowTests {
  private typealias Verdict = DaemonFollow.Verdict

  private static let soon = Verdict.lookAgain(after: .seconds(1))
  private static let later = Verdict.lookAgain(after: .seconds(5))

  /// The verdict on each answer, in order. Nil is a daemon that didn't answer.
  private func verdicts(_ start: DaemonFollow, _ answers: [DaemonStatus.Phase?]) -> [Verdict] {
    var follow = start
    return answers.map { follow.verdict(for: $0, macIsAsleep: false) }
  }

  private func times(_ count: Int, _ answer: DaemonStatus.Phase?) -> [DaemonStatus.Phase?] {
    Array(repeating: answer, count: count)
  }

  /// The verdicts on the first `count` answers of a run that goes on.
  private func stillLooking(_ count: Int) -> [Verdict] {
    Array(repeating: Self.soon, count: min(count, 30)) + Array(repeating: Self.later, count: max(count - 30, 0))
  }

  // MARK: Either way

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake])
  func `a daemon that is connected ends the run on`(start: DaemonFollow) {
    #expect(verdicts(start, [.connected]) == [.on])
  }

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake])
  func `a sign-in that expires while reconnecting is reported`(start: DaemonFollow) {
    #expect(verdicts(start, [.connecting, .connecting, .needsLogin]) == [Self.soon, Self.soon, .needsLogin])
  }

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake])
  func `a daemon that keeps reconnecting is followed without end, less often after 30 looks`(start: DaemonFollow) {
    #expect(verdicts(start, times(40, .connecting)) == stillLooking(40))
  }

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake])
  func `the 30th look in a row without an answer leaves the tunnel as it shows`(start: DaemonFollow) {
    #expect(verdicts(start, times(30, nil)) == stillLooking(29) + [.unknown])
  }

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake])
  func `a daemon that answers in time is on`(start: DaemonFollow) {
    #expect(verdicts(start, times(29, nil) + [.connected]) == stillLooking(29) + [.on])
  }

  // MARK: While awake

  @Test func `awake, off is final at once`() {
    #expect(verdicts(.whileAwake, [.off]) == [.off])
    #expect(verdicts(.whileAwake, [.connecting, .off]) == [Self.soon, .off])
  }

  @Test func `awake, silence before reconnecting doesn't count towards silence after it`() {
    #expect(verdicts(.whileAwake, times(5, nil) + times(20, .connecting) + times(5, nil)) == stillLooking(30))
  }

  /// NetBird 0.70 answers with an error while it waits to try its server again.
  @Test func `awake, a daemon that is silent between attempts to reconnect is followed to its sign-in`() {
    let attempts = Array(repeating: [DaemonStatus.Phase?.some(.connecting), nil, nil], count: 20).flatMap(\.self)
    #expect(verdicts(.whileAwake, attempts + [.needsLogin]) == stillLooking(60) + [.needsLogin])
  }

  // MARK: After a wake

  @Test func `after a wake, a daemon that is off for a while and then reconnects still ends in a sign-in`() {
    #expect(verdicts(.afterWake, times(12, .off) + [.connecting, .needsLogin]) == stillLooking(13) + [.needsLogin])
  }

  @Test func `after a wake, off is final once the daemon was reconnecting`() {
    #expect(verdicts(.afterWake, [.off, .connecting, .off]) == [Self.soon, Self.soon, .off])
  }

  @Test func `after a wake, off is final once the daemon was connected`() {
    #expect(verdicts(.afterWake, [.off, .connected, .off]) == [Self.soon, .on, .off])
  }

  @Test func `after a wake, the 30th off is final`() {
    #expect(verdicts(.afterWake, times(30, .off)) == stillLooking(29) + [.off])
  }

  /// NetBird 0.66 and older print plain text instead of JSON once they need a sign-in.
  @Test func `after a wake, a daemon that said off and then stopped answering is off`() {
    #expect(verdicts(.afterWake, times(2, .off) + times(28, nil)) == stillLooking(29) + [.off])
  }

  @Test func `after a wake, a daemon that stopped answering while reconnecting leaves the tunnel as it shows`() {
    let answers = times(3, .off) + times(2, .connecting) + times(30, nil)
    #expect(verdicts(.afterWake, answers) == stillLooking(34) + [.unknown])
  }

  // MARK: Asleep

  @Test(arguments: [DaemonFollow.whileAwake, .afterWake], [
    (DaemonStatus.Phase?.some(.off), DaemonFollow.Verdict.unknown), (.some(.connecting), .unknown), (nil, .unknown),
    (.some(.connected), .on), (.some(.needsLogin), .needsLogin),
  ])
  func `asleep, only connected and a sign-in count`(
    start: DaemonFollow, answer: (phase: DaemonStatus.Phase?, verdict: DaemonFollow.Verdict)
  ) {
    var follow = start
    #expect(follow.verdict(for: answer.phase, macIsAsleep: true) == answer.verdict)
  }
}
