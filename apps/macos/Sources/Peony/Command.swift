import Foundation

/// Runs a short-lived command to completion off the main actor.
nonisolated enum Command {
  struct Result: Sendable {
    var status: Int32
    var output: Data
    var succeeded: Bool { status == 0 }
    var text: String { String(decoding: output, as: UTF8.self) }
  }

  static func run(_ executable: String, _ arguments: String...) async throws -> Result {
    try await run(executable, arguments: arguments)
  }

  /// A command still running at its deadline. It has been sent SIGTERM.
  struct TimedOut: Error {}
  struct Prompted: Error {}

  /// Waits on the process and its output asynchronously, so a slow command never holds
  /// a thread of the concurrency pool, and a chatty one can't fill the pipe and deadlock.
  ///
  /// At the timeout the process is terminated, its output is cut off and `TimedOut` is thrown,
  /// even while a child it started still holds the pipe open. A cancelled caller ends it the
  /// same way, with `CancellationError`. Commands that may rightly take minutes, such as a
  /// sign-in or the root helper, pass no timeout.
  @concurrent
  static func run(
    _ executable: String, arguments: [String], input: Data? = nil, timeout: Duration? = nil,
    stopAtPrompt prompt: String? = nil
  ) async throws -> Result {
    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    let stdin = Pipe()
    if input != nil { process.standardInput = stdin }
    let exit = AsyncStream<Int32> { continuation in
      process.terminationHandler = { finished in
        continuation.yield(finished.terminationStatus)
        continuation.finish()
      }
    }

    try Task.checkCancellation()
    try process.run()
    defer {
      if process.isRunning { process.terminate() }
    }
    let reader = pipe.fileHandleForReading
    let chunks = AsyncStream<Data> { continuation in
      reader.readabilityHandler = { handle in
        let chunk = handle.availableData
        if chunk.isEmpty {
          handle.readabilityHandler = nil
          continuation.finish()
        } else {
          continuation.yield(chunk)
        }
      }
    }
    defer { reader.readabilityHandler = nil }
    if let input {
      stdin.fileHandleForWriting.write(input)
      try? stdin.fileHandleForWriting.close()
    }
    let finish: @Sendable () async throws -> Result = {
      var output = Data()
      let marker = prompt.map { Data($0.utf8) }
      for await chunk in chunks {
        output.append(chunk)
        if let marker, output.range(of: marker) != nil { throw Prompted() }
      }
      var status: Int32 = -1
      for await code in exit { status = code }
      try Task.checkCancellation()
      return Result(status: status, output: output)
    }
    guard let timeout else { return try await finish() }

    // The deadline races the whole wait, so a command that closes its output but never exits times out too.
    return try await withThrowingTaskGroup(of: Result?.self) { group in
      group.addTask { try await finish() }
      group.addTask {
        // Ends early when the caller is cancelled, so a cancel can't drop the deadline.
        try? await Task.sleep(for: timeout)
        return nil
      }
      defer { group.cancelAll() }
      if let result = try await group.next() ?? nil { return result }
      throw Task.isCancelled ? CancellationError() : TimedOut()
    }
  }
}
