import AppKit
import SwiftUI

/// What isn't the system's own. Everything else is a semantic colour, the person's accent colour
/// or a text style, so Peony follows the Mac it runs on.
public enum Brand {
  /// A plum-black, the colour of a peony's darkest petals. The app icon's and the logo's.
  public static let ink = Color(nsColor: NSColor(name: nil) { appearance in
    NSColor(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0xF2EFF0 : 0x1C0D12)
  })
  /// Secondary text. The system's label colour, faded, so it follows the system's appearance.
  /// Not `.secondary`, which is under 4.5 to 1 in light mode.
  public static let muted = Color.primary.opacity(0.7)
}

extension NSColor {
  convenience init(hex: UInt32, alpha: CGFloat = 1) {
    self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
              green: CGFloat((hex >> 8) & 0xFF) / 255,
              blue: CGFloat(hex & 0xFF) / 255,
              alpha: alpha)
  }
}

public enum Motion {
  public static let standard = Animation.smooth(duration: 0.18)
}

struct SectionLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Brand.muted)
  }
}
