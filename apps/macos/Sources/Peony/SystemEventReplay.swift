#if DEBUG
import AppKit

/// Stands in for macOS in `scripts/e2e.sh`, which can't make it sleep, wake or report an interface change.
/// On SIGUSR1 it replays the event named in `system-event` in the stand-in clients' folder, then deletes
/// the file, so the script knows it was taken. Nil without `PEONY_TOOLS_DIR`.
final class SystemEventReplay {
  private let signals: DispatchSourceSignal

  init?(interfacesChanged: @escaping () -> Void) {
    guard let folder = AppTools.standIns else { return nil }
    let file = URL(filePath: folder).appending(path: "system-event")
    signal(SIGUSR1, SIG_IGN) // Its default action would end the app before the source sees it.
    signals = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
    signals.setEventHandler {
      let event = (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
      let center = NSWorkspace.shared.notificationCenter
      switch event {
      case "interfaces": interfacesChanged()
      case "sleep": center.post(name: NSWorkspace.willSleepNotification, object: NSWorkspace.shared)
      case "wake": center.post(name: NSWorkspace.didWakeNotification, object: NSWorkspace.shared)
      default: return
      }
      try? FileManager.default.removeItem(at: file)
    }
    signals.activate()
  }
}
#endif
