import AppKit
import SwiftUI

/// One line of a tunnel tool's output. The id stays with the line when older lines are
/// dropped, so trimming the log doesn't make every row look new.
public struct LogLine: Identifiable, Equatable, Sendable {
  public let id: Int
  public let text: String

  public init(id: Int, text: String) {
    self.id = id
    self.text = text
  }
}

/// The output of the VPN client that ran last, newest at the bottom.
public struct LogView: View {
  // An old name, kept because macOS files the window's position under it.
  public static let windowID = "forti-log"
  let lines: [LogLine]

  public init(lines: [LogLine]) {
    self.lines = lines
  }

  /// What Copy All puts on the clipboard: every line, in order.
  var copiedText: String {
    lines.map(\.text).joined(separator: "\n")
  }

  public var body: some View {
    GeometryReader { window in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 2) {
          ForEach(lines) { line in
            Text(line.text)
              .font(.system(.subheadline, design: .monospaced))
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .padding(14)
        // A short log starts at the top, though the scroll view hangs from its end.
        .frame(minHeight: window.size.height, alignment: .top)
      }
      // Opens on the newest line and stays with it, until you scroll up to read.
      .defaultScrollAnchor(.bottom)
    }
    .overlay {
      if lines.isEmpty {
        ContentUnavailableView(
          "No Output Yet", systemImage: "text.alignleft", description: Text("Connect a VPN and its client's output appears here."))
      }
    }
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(copiedText, forType: .string)
        } label: {
          Label("Copy All", systemImage: "doc.on.doc")
        }
        .help("Copy All")
        .disabled(lines.isEmpty)
      }
    }
    .frame(minWidth: 480, minHeight: 280)
    .background(Color(nsColor: .textBackgroundColor))
  }
}
