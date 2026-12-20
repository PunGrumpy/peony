// Renders every panel state and Settings pane, in light and dark, so design changes can be
// reviewed without launching the app or connecting anything.
//
//   peony-snapshots panels <dir>   every panel state and Settings pane, light and dark
//   peony-snapshots icon <dir>     AppIcon.iconset and a 1024px preview
//   peony-snapshots gallery        a window to flip between demo and worst-case data
//   peony-snapshots break <dir>    every surface with every dataset
//   peony-snapshots contrast       the palette's contrast ratios; exits 1 if text misses its floor
import AppKit
import PeonyCore
import PeonyUI
import SwiftUI

let arguments = Array(CommandLine.arguments.dropFirst())
let mode = arguments.first ?? "panels"
if mode == "gallery" { Gallery.run() }
let output = URL(filePath: arguments.dropFirst().first ?? "Design/snapshots")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

/// The app icon: glossy petals on plum-black, with a rose inner ring.
struct AppIconView: View {
  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 185, style: .continuous)
        .fill(RadialGradient(
          colors: [Color(red: 0.25, green: 0.11, blue: 0.16), Brand.ink],
          center: UnitPoint(x: 0.5, y: 0.15), startRadius: 0, endRadius: 900))
        .overlay(
          RoundedRectangle(cornerRadius: 185, style: .continuous)
            .strokeBorder(.white.opacity(0.08), lineWidth: 3))
        .frame(width: 824, height: 824)
        .shadow(color: .black.opacity(0.35), radius: 20, y: 10)

      ZStack {
        LinearGradient(colors: [.white, Color(red: 0.86, green: 0.80, blue: 0.82)], startPoint: .top, endPoint: .bottom)
          .mask(PeonyMark(color: .white))
      }
      .frame(width: 560, height: 560)
      .shadow(color: .black.opacity(0.55), radius: 18, y: 14)
    }
    .frame(width: 1024, height: 1024)
  }
}



let work = Route(name: "Work", kind: .forti, endpoint: "vpn.acme.co")
let lab = Route(name: "Lab", kind: .netBird, endpoint: "netbird.acme.co")
let client = Route(name: "Client", kind: .openConnect, endpoint: "connect.client.com")
let home = Route(name: "Home", kind: .wireGuard, endpoint: "peony0")
let routes = [work, lab, client, home]
// More than the panel shows at once, so its list scrolls.
let manyRoutes = (1...12).map { Route(name: "Site \($0)", kind: .forti, endpoint: "vpn-\($0).acme.co") }
let since = Date(timeIntervalSince1970: 1_700_000_000)
let pausedAt = since.addingTimeInterval(754)

let states: [(String, PanelState)] = [
  ("welcome", PanelState()),
  ("off", PanelState(routes: routes)),
  ("off-many", PanelState(routes: manyRoutes)),
  ("connecting", PanelState(routes: routes, activeRouteID: work.id, connection: .connecting)),
  ("switching", PanelState(routes: routes, activeRouteID: work.id, nextRouteID: lab.id, connection: .disconnecting)),
  ("sign-in", PanelState(routes: routes, activeRouteID: lab.id, connection: .failed(.netBirdSignIn))),
  ("live", PanelState(
    routes: routes, activeRouteID: work.id, connection: .on(address: "10.122.0.8"), connectedSince: since, timerPausedAt: pausedAt, readyIn: "Ready in 2.4 s",
    destinations: [
      DestinationStatus(target: Probe.Target("gitlab.acme.co")!, reachability: .reachable(milliseconds: 23)),
      DestinationStatus(target: Probe.Target("10.11.219.9:22")!, reachability: .reachable(milliseconds: 31)),
      DestinationStatus(target: Probe.Target("grafana.acme.co")!, reachability: .unreachable),
    ])),
  ("dropped", PanelState(
    routes: routes, activeRouteID: work.id,
    connection: .failed(TunnelFailure(message: "The connection dropped.", wasConnected: true)))),
  ("failed-certificate", PanelState(
    routes: routes, activeRouteID: work.id,
    connection: .failed(TunnelFailure(
      message: "The server's certificate isn't trusted. If your admin confirms it, Peony can trust it for this VPN.",
      fix: .trustCertificate(pin: "a1b2c3d4…"))))),
  ("failed-helper", PanelState(
    routes: routes, activeRouteID: client.id,
    connection: .failed(TunnelFailure(
      message: "Peony needs a one-time admin approval to set up routes and DNS for VPNs.", fix: .installHelper)))),
  ("failed-helper-install", PanelState(
    routes: routes, activeRouteID: client.id,
    connection: .failed(TunnelFailure(
      message: "The helper wasn't installed. The administrator user name or password was incorrect.", fix: .installHelper)))),
]

@MainActor func render(_ view: some View, dark: Bool, to url: URL) {
  let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
  appearance.performAsCurrentDrawingAppearance {
    let renderer = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light))
    renderer.scale = 2
    guard let image = renderer.cgImage else { fatalError("Couldn't render \(url.lastPathComponent)") }
    let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try! data.write(to: url)
  }
}

func writePNG(_ view: some View, scale: CGFloat, to url: URL) {
  let renderer = ImageRenderer(content: view)
  renderer.scale = scale
  guard let image = renderer.cgImage else { fatalError("Couldn't render \(url.lastPathComponent)") }
  try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
}

if mode == "icon" {
  let iconset = output.appending(path: "AppIcon.iconset")
  try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
  for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
      let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
      writePNG(AppIconView(), scale: CGFloat(size * scale) / 1024, to: iconset.appending(path: name))
    }
  }
  writePNG(AppIconView(), scale: 1, to: output.appending(path: "AppIcon-1024.png"))
  // The mark at the sizes it lives at, and its menu bar states.
  let sheet = HStack(alignment: .center, spacing: 28) {
    PeonyMark(color: Brand.ink).frame(width: 96, height: 96)
    PeonyMark(color: Brand.ink).frame(width: 32, height: 32)
    PeonyMark(color: Brand.ink).frame(width: 16, height: 16)
    ForEach(0...PeonyMark.shapeCount, id: \.self) { PeonyMark(filled: $0, color: .black).frame(width: 16, height: 16) }
    HStack(spacing: 7) {
      PeonyMark(color: Brand.ink).frame(width: 22, height: 22)
      // The lockup keeps New York: it is the logo, not interface text.
      Text("Peony").font(.system(size: 22, weight: .medium, design: .serif)).tracking(-0.77).foregroundStyle(Brand.ink)
    }
  }
  .padding(24)
  .background(Color(white: 0.97))
  writePNG(sheet, scale: 3, to: output.appending(path: "mark-sheet.png"))
  print("Wrote \(iconset.path)")
  exit(0)
}

if mode == "contrast" {
  // Apple's floor for text up to 17 points.
  let floor = 4.5
  let appearances: [(label: String, name: NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]
  // What the panel draws, over the window background its material is nearest to, and the log.
  let pairs = [
    ("primary", "window"), ("muted", "window"), ("primary", "page"),
  ]
  let palette = [
    "primary": Color.primary, "window": Color(nsColor: .windowBackgroundColor),
    "muted": Brand.muted, "page": Color(nsColor: .textBackgroundColor),
  ]

  func luminance(_ rgb: [Double]) -> Double {
    let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
  }

  var passes = true
  for appearance in appearances {
    var rgba: [String: [Double]] = [:]
    NSAppearance(named: appearance.name)!.performAsCurrentDrawingAppearance {
      for (name, color) in palette {
        let srgb = NSColor(color).usingColorSpace(.sRGB)!
        rgba[name] = [srgb.redComponent, srgb.greenComponent, srgb.blueComponent, srgb.alphaComponent].map(Double.init)
      }
    }
    for (text, background) in pairs {
      // The system's label colours are see-through, so lay the text over its background first.
      let (over, under) = (rgba[text]!, rgba[background]!)
      let drawn = (0..<3).map { over[$0] * over[3] + under[$0] * (1 - over[3]) }
      let (a, b) = (luminance(drawn), luminance(under))
      let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
      let fails = ratio < floor
      if fails { passes = false }
      let verdict = fails ? "under \(floor)" : "≥ \(floor)"
      print(appearance.label.padding(toLength: 16, withPad: " ", startingAt: 0)
        + "\(text) on \(background)".padding(toLength: 20, withPad: " ", startingAt: 0)
        + String(format: "%6.2f  ", ratio) + verdict)
    }
  }
  exit(passes ? 0 : 1)
}

if mode == "break" {
  _ = NSApplication.shared
  for dataset in Dataset.allCases {
    let name = "\(dataset)"
    for dark in [false, true] {
      renderInWindow(DatasetView(dataset: dataset, surface: .panel), dark: dark,
                     to: output.appending(path: "break-panel-\(name)-\(dark ? "dark" : "light").png"))
    }
    renderInWindow(DatasetView(dataset: dataset, surface: .panel).environment(\.layoutDirection, .rightToLeft), dark: false,
                   to: output.appending(path: "break-panel-\(name)-rtl.png"))
    renderInWindow(DatasetView(dataset: dataset, surface: .panel), dark: false, highContrast: true,
                   to: output.appending(path: "break-panel-\(name)-contrast.png"))
    for surface in DatasetView.Surface.allCases where surface != .panel {
      for dark in [false, true] {
        renderInWindow(DatasetView(dataset: dataset, surface: surface), dark: dark,
                       to: output.appending(path: "break-\(surface)-\(name)-\(dark ? "dark" : "light").png"))
      }
    }
  }
  render(HStack(spacing: 4) {
    MenuBarLabel(filledPetals: PeonyMark.shapeCount, title: MenuBarLabel.shortened(Dataset.worstRoutes[0].name), status: "")
  }.font(.system(size: 13)).padding(5).background(Color(white: 0.93)), dark: false, to: output.appending(path: "break-menubar.png"))
  exit(0)
}

// The menu bar item in each state, on a light and a dark bar.
let bar = HStack(spacing: 18) {
  MenuBarLabel(filledPetals: 0, title: nil, status: "Peony, not connected")
  HStack(spacing: 4) { MenuBarLabel(filledPetals: 1, title: "Work…", status: "Peony, connecting to Work") }
  HStack(spacing: 4) { MenuBarLabel(filledPetals: PeonyMark.shapeCount, title: "Work", status: "Peony, connected to Work") }
  MenuBarLabel(filledPetals: 0, title: nil, alert: true, status: "Peony, disconnected from Work")
}
.font(.system(size: 13))
.padding(.horizontal, 14)
.padding(.vertical, 5)

for dark in [false, true] {
  render(bar.foregroundStyle(dark ? .white : .black).background(dark ? Color(white: 0.16) : Color(white: 0.93)),
         dark: dark, to: output.appending(path: "menubar-\(dark ? "dark" : "light").png"))
}
// Settings panes. Forms are AppKit controls, which ImageRenderer can't draw, so these go
// through a window that never comes on screen. cacheDisplay draws only the view, so the
// window's background goes under it, or a pane's unfilled parts come out see-through.
// Without a size, the window takes the view's own.
@MainActor func renderInWindow(_ view: some View, size: CGSize? = nil, dark: Bool, highContrast: Bool = false, to url: URL) {
  let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
  let size = size ?? host.fittingSize
  let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
  window.appearance = NSAppearance(named: highContrast ? (dark ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua) : (dark ? .darkAqua : .aqua))
  window.contentView = host
  // A turn of the run loop lets the form lay out and its fields load their values.
  RunLoop.main.run(until: .now + 0.3)
  host.layoutSubtreeIfNeeded()
  guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("Couldn't render \(url.lastPathComponent)") }
  host.cacheDisplay(in: host.bounds, to: bitmap)
  try! bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

_ = NSApplication.shared
// The panel draws no background of its own, so here it sits on the window's instead of the menu bar's material.
// The tint is macOS's default accent, so a render doesn't depend on the colour chosen on the Mac that made it.
for (name, state) in states {
  for dark in [false, true] {
    renderInWindow(PanelView(state: state, actions: PanelActions()).tint(.blue), dark: dark,
                   to: output.appending(path: "panel-\(name)-\(dark ? "dark" : "light").png"))
  }
}

let cli = "/Applications/Peony.app/Contents/Helpers/peony"
let office = Profile(
  name: "Office",
  kind: .forti(.init(host: "vpn.acme.co", login: .password(username: "alex"))),
  destinations: ["gitlab.acme.co", "10.11.219.9:22"])
var broken = ProfileDraft(office, hasSavedSecret: true)
broken.forti.host = "vpn acme co"
broken.forti.port = 0
broken.fortiUsername = ""
broken.forti.trustedCert = "a1b2c3"
broken.hosts = "gitlab.acme.co, :22"
var newForti = ProfileDraft()
newForti.name = "Office"
newForti.forti.host = "https://vpn.acme.co"
var newWireGuard = ProfileDraft()
newWireGuard.type = .wireGuard
newWireGuard.name = "Home"
newWireGuard.secret = "[Interface]\nPrivateKey = …\nPostUp = ./route.sh\n\n[Peer]\nPublicKey = …\n"
let deletion = ProfileForm.Deletion(name: "Office", isInUse: false, keychainContents: .password, perform: {})

let panes: [(String, CGSize, AnyView)] = [
  ("general", CGSize(width: 540, height: 300), AnyView(GeneralPane(helper: .installed, opensAtLogin: true))),
  ("general-notices", CGSize(width: 540, height: 420), AnyView(GeneralPane(
    helper: .missing, helperNotice: "The administrator didn't approve the helper.", opensAtLogin: false,
    loginNotice: "macOS didn't allow opening at login. Move Peony to Applications and try again.",
    globalShortcuts: true))),
  ("agents", CGSize(width: 540, height: 380), AnyView(AgentsPane(
    isEnabled: .constant(true),
    rows: [
      .init(agent: .claudeCode, isInstalled: true, install: AgentSetup.install(.claudeCode, cli: cli)),
      .init(agent: .codex, isInstalled: false, install: AgentSetup.install(.codex, cli: cli)),
      .init(agent: .cursor, isInstalled: true, install: AgentSetup.install(.cursor, cli: cli)),
    ]))),
  ("edit", CGSize(width: 540, height: 680), AnyView(ProfileForm(
    draft: .constant(ProfileDraft(office, hasSavedSecret: true)), isNew: false, revealsAllProblems: true,
    missingTool: nil, status: ProfileForm.Status(state: .on(address: "10.122.0.8"), isLocked: false, setOn: { _ in }),
    deletion: deletion))),
  ("edit-errors", CGSize(width: 540, height: 820), AnyView(ProfileForm(
    draft: .constant(broken), isNew: false, revealsAllProblems: true, missingTool: nil, deletion: deletion))),
  ("add", CGSize(width: 500, height: 480), AnyView(AddVPNSheet(draft: .constant(ProfileDraft()), missingTool: nil))),
  ("add-errors", CGSize(width: 500, height: 480), AnyView(AddVPNSheet(
    draft: .constant(newForti), revealsAllProblems: true, missingTool: VPNType.forti.tool))),
  // The sheet's form on its own, tall enough to show the configuration editor.
  ("add-config-errors", CGSize(width: 500, height: 760), AnyView(ProfileForm(
    draft: .constant(newWireGuard), isNew: true, revealsAllProblems: true, missingTool: VPNType.wireGuard.tool))),
]
for (name, size, view) in panes {
  for dark in [false, true] {
    renderInWindow(view, size: size, dark: dark, to: output.appending(path: "settings-\(name)-\(dark ? "dark" : "light").png"))
  }
}
// The log window, empty and holding a short made-up connect. Its scroll view is AppKit too.
let logLines = [
  "Connecting to vpn.acme.co:443",
  "Connected to gateway.",
  "Authenticated.",
  "Remote gateway has allocated a VPN.",
  "Got address: 10.122.0.8",
  "Negotiation complete.",
  "Interface ppp0 is UP.",
  "Setting new routes...",
  "Adding VPN nameservers...",
  "Tunnel is up and running.",
].enumerated().map { LogLine(id: $0.offset, text: $0.element) }
let logs: [(String, [LogLine])] = [("empty", []), ("lines", logLines)]
for (name, lines) in logs {
  for dark in [false, true] {
    renderInWindow(LogView(lines: lines), size: CGSize(width: 640, height: 420), dark: dark,
                   to: output.appending(path: "log-\(name)-\(dark ? "dark" : "light").png"))
  }
}
print("Wrote \((states.count + panes.count + logs.count) * 2 + 2) snapshots to \(output.path)")
