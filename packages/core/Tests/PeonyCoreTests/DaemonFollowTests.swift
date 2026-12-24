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
    #expect(verdicts(start, times(40, .connecting))
      == Array(repeating: Self.soon, count: 30) + Array(repeating: Self.later, count: 10))
  }

  // MARK: While awake

  @Test func `awake, off is final at once`() {
    #expect(verdicts(.whileAwake, [.off]) == [.off])
    #expect(verdicts(.whileAwake, [.connecting, .off]) == [Self.soon, .off])
  }

  @Test func `awake, the 10th look without an answer leaves the tunnel as it shows`() {
    #expect(verdicts(.whileAwake, times(10, nil)) == Array(repeating: Self.soon, count: 9) + [.unknown])
  }

  @Test func `awake, a daemon that answers in time is on`() {
    #expect(verdicts(.whileAwake, times(9, nil) + [.connected]) == Array(repeating: Self.soon, count: 9) + [.on])
  }

  @Test func `awake, reconnecting between silent looks doesn't use them up`() {
    let answers = times(5, nil) + times(20, .connecting) + times(5, nil)
    #expect(verdicts(.whileAwake, answers) == Array(repeating: Self.soon, count: 29) + [.unknown])
  }

  // MARK: After a wake

  @Test func `after a wake, off for longer than the awake bound still ends in a sign-in`() {
    #expect(verdicts(.afterWake, times(12, .off) + [.connecting, .needsLogin])
      == Array(repeating: Self.soon, count: 13) + [.needsLogin])
  }

  @Test func `after a wake, the 30th off is final`() {
    #expect(verdicts(.afterWake, times(30, .off)) == Array(repeating: Self.soon, count: 29) + [.off])
  }

  /// NetBird 0.66 and older print plain text instead of JSON once they need a sign-in.
  @Test func `after a wake, a daemon that said off and then stopped answering is off`() {
    #expect(verdicts(.afterWake, times(2, .off) + times(28, nil)) == Array(repeating: Self.soon, count: 29) + [.off])
  }

  @Test func `after a wake, a daemon that never answers leaves the tunnel as it shows`() {
    #expect(verdicts(.afterWake, times(30, nil)) == Array(repeating: Self.soon, count: 29) + [.unknown])
  }

  @Test func `after a wake, a daemon that stopped answering while reconnecting leaves the tunnel as it shows`() {
    let answers = times(3, .off) + times(2, .connecting) + times(27, nil)
    #expect(verdicts(.afterWake, answers)
      == Array(repeating: Self.soon, count: 30) + [Self.later, .unknown])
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
