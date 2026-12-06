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
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 2) {
          ForEach(lines) { line in
            Text(line.text)
              .font(Typeface.mono)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .padding(14)
      }
      .overlay {
        if lines.isEmpty {
          VStack(spacing: 6) {
            Text("No output yet")
              .font(Typeface.display(20))
              .tracking(Typeface.displayTracking(20))
            Text("Connect a VPN and its client's output appears here.")
              .font(Typeface.body)
              .foregroundStyle(Brand.muted)
          }
        }
      }
      // The newest id, not the count: the count stops changing once the log is full.
      .onChange(of: lines.last?.id) { _, newest in
        if let newest { proxy.scrollTo(newest, anchor: .bottom) }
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
    .background(Brand.paper)
    .foregroundStyle(Brand.ink)
  }
}
