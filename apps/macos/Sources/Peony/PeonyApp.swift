import AppKit
import PeonyUI
import SwiftUI

@main
struct PeonyApp: App {
  @NSApplicationDelegateAdaptor private var delegate: AppDelegate

  init() {
    UserDefaults.standard.register(defaults: [ControlServer.enabledKey: true])
  }

  var body: some Scene {
    MenuBarExtra {
      Panel(model: delegate.model)
    } label: {
      let menuBar = delegate.model.menuBar
      MenuBarLabel(filledPetals: menuBar.petals, title: menuBar.title, alert: menuBar.alert, status: menuBar.status)
    }
    .menuBarExtraStyle(.window)

    Window("Peony Settings", id: "settings") {
      SettingsView(model: delegate.model)
    }
    .windowToolbarStyle(.unified)
    .windowResizability(.contentMinSize)
    .defaultSize(width: 760, height: 600)

    Window("Peony Log", id: LogView.windowID) {
      LogView(lines: delegate.model.connection.log)
    }
    .windowResizability(.contentMinSize)
    .defaultSize(width: 640, height: 420)
  }
}

/// Binds the panel to live state and gives its actions a way to open windows.
private struct Panel: View {
  let model: AppModel
  @Environment(\.openWindow) private var openWindow

  var body: some View {
    PanelView(state: model.panelState, actions: model.actions(openSettings: {
      openWindow(id: "settings")
      NSApp.activate()
    }))
      .background(PanelAnchor())
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  let model = AppModel()

  func applicationWillTerminate(_ notification: Notification) {
    model.quit()
  }
}
