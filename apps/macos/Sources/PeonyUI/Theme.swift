import AppKit
import SwiftUI

/// Peony's palette: ink on paper with one accent, after Keiki.
/// Every colour adapts to dark mode, where paper becomes a warm near-black.
public enum Brand {
  /// A plum-black, the colour of a peony's darkest petals.
  public static let ink = adaptive(light: 0x1C0D12, dark: 0xF2EFF0)
  public static let paper = adaptive(light: 0xFCFBFB, dark: 0x171415)
  /// Raised surfaces: the active route card.
  public static let surface = adaptive(light: 0xFFFFFF, dark: 0x373134)
  /// Resting cards and chips: a wash of ink, so it reads on the material in both modes.
  public static let chip = adaptive(light: 0x1C0D12, dark: 0xFFFFFF, alpha: 0.055)
  public static let muted = adaptive(light: 0x71696C, dark: 0xA29A9D)
  public static let hairline = adaptive(light: 0x1C0D12, dark: 0xFFFFFF, alpha: 0.08)
  /// A muted peony rose, used only for "this is live".
  public static let rose = adaptive(light: 0xC85C7C, dark: 0xE07C98)
  public static let warning = adaptive(light: 0xAF4E25, dark: 0xE88B5E)

  static func adaptive(light: UInt32, dark: UInt32, alpha: CGFloat = 1) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
      let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      return NSColor(hex: isDark ? dark : light, alpha: alpha)
    })
  }
}

extension NSColor {
  convenience init(hex: UInt32, alpha: CGFloat = 1) {
    self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
              green: CGFloat((hex >> 8) & 0xFF) / 255,
              blue: CGFloat(hex & 0xFF) / 255,
              alpha: alpha)
  }
}

/// Three voices, serif, sans and mono, using the system's own.
public enum Typeface {
  /// New York for headlines. Tracking tightens as size grows.
  public static func display(_ size: CGFloat) -> Font {
    .system(size: size, weight: .medium, design: .serif)
  }

  public static func displayTracking(_ size: CGFloat) -> CGFloat { -0.035 * size }

  public static let body = Font.system(size: 13)
  public static let bodyEmphasis = Font.system(size: 13, weight: .medium)
  public static let caption = Font.system(size: 11.5)
  /// SF Mono for technical values.
  public static let mono = Font.system(size: 11.5, design: .monospaced)
}

public enum Motion {
  public static let standard = Animation.smooth(duration: 0.18)
}

/// Feedback on press, not release. Scale alone: fading too would flicker the text.
public struct PressableStyle: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
  }
}

struct SectionLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .font(Typeface.caption.weight(.semibold))
      .foregroundStyle(Brand.muted)
  }
}
