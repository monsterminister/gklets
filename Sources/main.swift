// Gklets – a lightweight GeekTool successor for macOS
// Shell and image widgets on the desktop, configured via JSON.
// Build: ./build.sh

import AppKit
import Carbon.HIToolbox

// MARK: - Configuration

struct GkletConfig: Codable {
    var name: String?
    var type: String?          // "shell" (default) | "image"
    var enabled: Bool?
    var command: String?       // shell: command
    var path: String?          // image: file path or URL
    var interval: Double?      // seconds, default 10 (0 = run once)
    var timeout: Double?       // seconds, default 10
    var x: Double              // distance from the anchor (see anchor)
    var y: Double
    var width: Double
    var height: Double
    var autoSize: Bool?        // true = the size follows the output (shell Gklets); width/height are then only a fallback
    var screen: Int?           // 0 = main display
    var anchor: String?        // topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight
    var onClick: String?       // shell command run on click, e.g. "open -b com.apple.iCal"
    var aboveIcons: Bool?      // true = above the desktop icons (directly clickable), overrides the global setting
    var font: String?          // font name, "system" or "mono" (default)
    var fontSize: Double?
    var fontWeight: String?    // ultralight, thin, light, regular, medium, semibold, bold, heavy
    var color: String?         // #RRGGBB or #RRGGBBAA
    var background: String?
    var align: String?         // left | center | right
    var lineStyles: [LineStyle]?  // per output line: font, fontSize, fontWeight, color (the last one repeats)
    var shadow: Bool?
    var cornerRadius: Double?
    var padding: Double?
}

/// Font and color for one output line; missing values come from the Gklet itself.
struct LineStyle: Codable {
    var font: String?
    var fontSize: Double?
    var fontWeight: String?
    var color: String?
    var spaceBefore: Double?   // extra space above this line, in points
}

struct AppConfig: Codable {
    var shell: String?
    var path: String?
    var gklets: [GkletConfig]
    var peekHotkey: String?    // global shortcut to show all Gklets, e.g. "ctrl+opt+cmd+space" ("" = off)
    var peekSeconds: Double?   // how long they stay in front, default 2
    var peekVeil: Double?      // strength of the frosted background while peeking, 0 (off) … 1, default 0.5
    var aboveIcons: Bool?      // default for all Gklets: false = behind the desktop icons (default), true = above
    var peekColor: String?     // tint of that background, "#RRGGBB" or "#RRGGBBAA", default "#00000033"
    var peekBackground: String?   // "windows" (default: frosted windows), "wallpaper" or a path to a picture
}

enum Paths {
    /// GKLETS_CONFIG_DIR overrides the folder (for testing a fresh install).
    static let override = ProcessInfo.processInfo.environment["GKLETS_CONFIG_DIR"]
    static let dir = override.map { URL(fileURLWithPath: $0, isDirectory: true) }
        ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/gklets", isDirectory: true)
    static let config = dir.appendingPathComponent("config.json")
    static let scripts = dir.appendingPathComponent("scripts", isDirectory: true)
    static let images = dir.appendingPathComponent("images", isDirectory: true)
    static let launchAgent = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/LaunchAgents/at.local.gklets.plist")
}

/// Minimal config used only if the bundled Defaults/config.json is missing.
let fallbackConfigJSON = #"{ "gklets": [] }"#

// MARK: - Anchoring

/// Nine anchor points on the screen. x/y in the config are distances from the matching edge
/// (for "middle"/"center": the offset from the screen center), measured within the visible area
/// excluding menu bar and Dock. This keeps a Gklet in its corner on every screen size.
enum Anchor: String, CaseIterable {
    case topLeft, top, topRight, left, center, right, bottomLeft, bottom, bottomRight

    private var idx: Int { Anchor.allCases.firstIndex(of: self)! }
    var col: Int { idx % 3 }   // 0 left, 1 center, 2 right
    var row: Int { idx / 3 }   // 0 top, 1 middle, 2 bottom
    static func at(col: Int, row: Int) -> Anchor { allCases[row * 3 + col] }

    var title: String {
        L(["Top left", "Top center", "Top right",
           "Middle left", "Center", "Middle right",
           "Bottom left", "Bottom center", "Bottom right"][idx])
    }
    var symbol: String {
        ["arrow.up.left", "arrow.up", "arrow.up.right",
         "arrow.left", "circle.circle", "arrow.right",
         "arrow.down.left", "arrow.down", "arrow.down.right"][idx]
    }

    func frame(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, in vf: NSRect) -> NSRect {
        let ox = col == 0 ? vf.minX + x : col == 1 ? vf.midX - w / 2 + x : vf.maxX - w - x
        let oy = row == 0 ? vf.maxY - y - h : row == 1 ? vf.midY - h / 2 - y : vf.minY + y
        return NSRect(x: ox, y: oy, width: w, height: h)
    }

    func offsets(of f: NSRect, in vf: NSRect) -> (x: Double, y: Double) {
        let x = col == 0 ? f.minX - vf.minX : col == 1 ? f.midX - vf.midX : vf.maxX - f.maxX
        let y = row == 0 ? vf.maxY - f.maxY : row == 1 ? vf.midY - f.midY : f.minY - vf.minY
        return (Double(x.rounded()), Double(y.rounded()))
    }

    /// Anchor of the screen third that contains the center of the Gklet.
    static func nearest(to f: NSRect, in vf: NSRect) -> Anchor {
        let rx = (f.midX - vf.minX) / vf.width
        let ry = (vf.maxY - f.midY) / vf.height
        return at(col: rx < 1.0 / 3 ? 0 : rx > 2.0 / 3 ? 2 : 1,
                  row: ry < 1.0 / 3 ? 0 : ry > 2.0 / 3 ? 2 : 1)
    }
}

/// Keeps a rectangle inside the visible screen area (e.g. after a display change).
func clamp(_ f: NSRect, to vf: NSRect) -> NSRect {
    var r = f
    r.origin.x = min(max(r.minX, vf.minX), max(vf.minX, vf.maxX - r.width))
    r.origin.y = min(max(r.minY, vf.minY), max(vf.minY, vf.maxY - r.height))
    return r
}

// MARK: - Localization

/// UI text: English is the base language in code; translations live in <lang>.lproj/Localizable.strings.
func L(_ key: String) -> String { NSLocalizedString(key, comment: "") }

// MARK: - Helpers

func parseColor(_ hex: String?, fallback: NSColor) -> NSColor {
    guard var s = hex?.trimmingCharacters(in: .whitespaces), !s.isEmpty else { return fallback }
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return fallback }
    let hasAlpha = s.count == 8
    let r = CGFloat((v >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
    let g = CGFloat((v >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
    let b = CGFloat((v >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
    let a = hasAlpha ? CGFloat(v & 0xFF) / 255 : 1
    return NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func makeFont(_ c: GkletConfig) -> NSFont { makeFont(name: c.font, size: c.fontSize, weight: c.fontWeight) }

func makeFont(name: String?, size: Double?, weight: String?) -> NSFont {
    let size = CGFloat(size ?? 13)
    let w: NSFont.Weight = {
        switch (weight ?? "regular").lowercased() {
        case "ultralight": return .ultraLight
        case "thin": return .thin
        case "light": return .light
        case "medium": return .medium
        case "semibold": return .semibold
        case "bold": return .bold
        case "heavy": return .heavy
        case "black": return .black
        default: return .regular
        }
    }()
    switch (name ?? "mono").lowercased() {
    case "mono", "monospace": return .monospacedSystemFont(ofSize: size, weight: w)
    case "system": return .systemFont(ofSize: size, weight: w)
    default: return NSFont(name: name!, size: size) ?? .monospacedSystemFont(ofSize: size, weight: w)
    }
}

// MARK: - ANSI colors

/// Removes terminal control sequences except color/style codes (ESC[…m), plus backspace overstrikes.
let terminalJunkRegex = try! NSRegularExpression(
    pattern: "\u{1B}\\[[0-9;?]*[A-Za-ln-z]|\u{1B}[()][A-Za-z0-9]|\u{1B}[=>]|.\u{08}")
func cleanTerminalOutput(_ s: String) -> String {
    terminalJunkRegex.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "")
}

let sgrRegex = try! NSRegularExpression(pattern: "\u{1B}\\[([0-9;]*)m")

/// The 16 standard colors, tuned for a dark desktop background.
let ansiPalette: [UInt32] = [
    0x3A3A3A, 0xFF5F57, 0x28C840, 0xFEBC2E, 0x4AA8FF, 0xC678DD, 0x56D4DD, 0xDDDDDD,
    0x808080, 0xFF7B72, 0x5EF2B5, 0xFFE066, 0x79C0FF, 0xD2A8FF, 0x7EE7F0, 0xFFFFFF,
]

func rgb(_ v: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
            blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

func xterm256(_ n: Int) -> NSColor {
    switch n {
    case 0..<16: return rgb(ansiPalette[n])
    case 16..<232:
        let l: [UInt32] = [0, 95, 135, 175, 215, 255], i = n - 16
        return rgb(l[i / 36] << 16 | l[(i / 6) % 6] << 8 | l[i % 6])
    case 232..<256:
        let g = UInt32(8 + 10 * (n - 232))
        return rgb(g << 16 | g << 8 | g)
    default: return .white
    }
}

/// Converts text with ANSI codes into attributed text.
/// Supports: bold, dim, italic, underline, inverse, 16/256/RGB colors.
func ansiAttributed(_ s: String, font: NSFont, color: NSColor, alignment: NSTextAlignment,
                    lineFonts: [NSFont] = [], lineColors: [NSColor?] = [],
                    lineSpacesBefore: [CGFloat] = []) -> NSAttributedString {
    let para = NSMutableParagraphStyle()
    para.alignment = alignment
    // one paragraph style per line when lines have their own spacing (the last value repeats)
    let paras: [NSParagraphStyle] = lineSpacesBefore.map { space in
        let p = NSMutableParagraphStyle()
        p.alignment = alignment
        p.paragraphSpacingBefore = space
        return p
    }
    let out = NSMutableAttributedString()
    var fg: NSColor?, bg: NSColor?
    var bold = false, dim = false, italic = false, underline = false, inverse = false
    var line = 0   // index of the output line being emitted (for lineFonts/lineColors; the last one repeats)

    func attrs() -> [NSAttributedString.Key: Any] {
        var f = lineFonts.isEmpty ? font : lineFonts[min(line, lineFonts.count - 1)]
        let lineColor = lineColors.isEmpty ? nil : lineColors[min(line, lineColors.count - 1)]
        if bold { f = NSFontManager.shared.convert(f, toHaveTrait: .boldFontMask) }
        if italic { f = NSFontManager.shared.convert(f, toHaveTrait: .italicFontMask) }
        var text = fg ?? lineColor ?? color
        var back = bg
        if inverse { back = fg ?? lineColor ?? color; text = bg ?? .black }
        if dim { text = text.withAlphaComponent(text.alphaComponent * 0.5) }
        let lineIndex = paras.isEmpty ? 0 : min(line, paras.count - 1)
        var a: [NSAttributedString.Key: Any] = [.font: f, .foregroundColor: text,
                                                .paragraphStyle: paras.isEmpty ? para : paras[lineIndex]]
        if let back { a[.backgroundColor] = back }
        if underline { a[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        return a
    }

    let ns = s as NSString
    var pos = 0
    func emit(upTo end: Int) {
        guard end > pos else { return }
        let chunk = ns.substring(with: NSRange(location: pos, length: end - pos))
        // split at line breaks so every line gets its own style
        for (i, part) in chunk.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            if i > 0 {
                out.append(NSAttributedString(string: "\n", attributes: attrs()))
                line += 1
            }
            if !part.isEmpty { out.append(NSAttributedString(string: String(part), attributes: attrs())) }
        }
    }
    for m in sgrRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        emit(upTo: m.range.location)
        let p = ns.substring(with: m.range(at: 1))
        let codes = p.isEmpty ? [0] : p.split(separator: ";", omittingEmptySubsequences: false).map { Int($0) ?? 0 }
        var i = 0
        while i < codes.count {
            let c = codes[i]
            switch c {
            case 0: fg = nil; bg = nil; bold = false; dim = false; italic = false; underline = false; inverse = false
            case 1: bold = true
            case 2: dim = true
            case 3: italic = true
            case 4: underline = true
            case 7: inverse = true
            case 22: bold = false; dim = false
            case 23: italic = false
            case 24: underline = false
            case 27: inverse = false
            case 30...37: fg = rgb(ansiPalette[c - 30])
            case 90...97: fg = rgb(ansiPalette[c - 90 + 8])
            case 39: fg = nil
            case 40...47: bg = rgb(ansiPalette[c - 40])
            case 100...107: bg = rgb(ansiPalette[c - 100 + 8])
            case 49: bg = nil
            case 38, 48:
                var col: NSColor?
                if i + 2 < codes.count, codes[i + 1] == 5 {
                    col = xterm256(codes[i + 2]); i += 2
                } else if i + 4 < codes.count, codes[i + 1] == 2 {
                    col = NSColor(srgbRed: CGFloat(codes[i + 2]) / 255, green: CGFloat(codes[i + 3]) / 255,
                                  blue: CGFloat(codes[i + 4]) / 255, alpha: 1)
                    i += 4
                }
                if c == 38 { fg = col } else { bg = col }
            default: break
            }
            i += 1
        }
        pos = m.range.location + m.range.length
    }
    emit(upTo: ns.length)
    return out
}

/// Call right before runModal: keeps a dialog in front of everything, also the edit-mode
/// background. runModal resets the window level to the modal panel level, which is below
/// that background – so the level is set again as soon as the modal loop is running.
/// (Without this the dialog hides behind the background and the app seems frozen.)
@MainActor func keepInFront(_ window: NSWindow) {
    window.level = AppController.dialogLevel
    RunLoop.main.perform(inModes: [.modalPanel]) {
        MainActor.assumeIsolated {
            window.level = AppController.dialogLevel
            window.orderFrontRegardless()
        }
    }
}

/// Loads a picture from a file path or web address; `completion` runs on the main thread.
func loadPicture(_ source: String, timeout: Double, completion: @escaping (NSImage?) -> Void) {
    if source.contains("://"), let url = URL(string: source) {
        // web images (webcams, satellite pictures): always fetch a fresh copy, never from a cache
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        request.setValue("Gklets", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            let img = data.flatMap { NSImage(data: $0) }
            DispatchQueue.main.async { completion(img) }
        }.resume()
    } else {
        DispatchQueue.global(qos: .utility).async {
            let img = NSImage(contentsOf: URL(fileURLWithPath: (source as NSString).expandingTildeInPath))
            DispatchQueue.main.async { completion(img) }
        }
    }
}

/// Runs a shell command asynchronously with a timeout. Never blocks the main thread.
func runShell(_ command: String, shell: String, path: String, timeout: Double,
              completion: @escaping (String) -> Void) {
    DispatchQueue.global(qos: .utility).async {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: shell)
        p.arguments = ["-c", command]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = path
        env["TERM"] = "dumb"
        if env["LANG"] == nil {   // use the system language (e.g. de_AT.UTF-8) for dates and names
            let id = Locale.current.identifier.split(separator: "@").first.map(String.init) ?? "en_US"
            env["LANG"] = id + ".UTF-8"
        }
        p.environment = env
        p.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice

        do { try p.run() } catch {
            DispatchQueue.main.async { completion("⚠️ \(error.localizedDescription)") }
            return
        }
        var data = Data()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            data = pipe.fileHandleForReading.readDataToEndOfFile()
            done.signal()
        }
        let output: String
        if done.wait(timeout: .now() + timeout) == .timedOut {
            p.terminate()
            output = "⏱ Timeout nach \(Int(timeout)) s"
        } else {
            p.waitUntilExit()
            output = String(decoding: data, as: UTF8.self)
        }
        let cleaned = cleanTerminalOutput(output).trimmingCharacters(in: .newlines)
        DispatchQueue.main.async { completion(cleaned) }
    }
}

// MARK: - Views

/// Sits on top of the content; in edit mode it handles mouse events for moving/resizing.
final class EditOverlay: NSView {
    var editing = false { didSet { needsDisplay = true } }
    var selected = false { didSet { needsDisplay = true } }
    var title = ""
    var onFrameCommitted: (() -> Void)?
    var onSelect: (() -> Void)?
    var onClick: (() -> Void)?
    /// Clickable outside edit mode (only if a click action is configured)
    var clickable = false { didSet { window?.invalidateCursorRects(for: self) } }
    /// false = the size comes from the output (autoSize): no resize grip, dragging only moves
    var resizable = true { didSet { needsDisplay = true } }
    private var resizing = false
    private var startMouse = NSPoint.zero
    private var startFrame = NSRect.zero
    private let grip: CGFloat = 18

    override func hitTest(_ point: NSPoint) -> NSView? { (editing || clickable) ? super.hitTest(point) : nil }
    override func resetCursorRects() {
        if clickable && !editing { addCursorRect(bounds, cursor: .pointingHand) }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard editing else { return }
        let tint: NSColor = selected ? .systemOrange : .systemYellow
        tint.withAlphaComponent(selected ? 0.22 : 0.12).setFill()
        bounds.fill()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 1.5, dy: 1.5))
        border.lineWidth = selected ? 3 : 2
        if !selected { border.setLineDash([6, 4], count: 2, phase: 0) }
        tint.setStroke()
        border.stroke()
        // resize grip at the bottom right
        guard resizable else { (" \(title) " as NSString).draw(at: NSPoint(x: 3, y: bounds.maxY - 15), withAttributes: titleAttributes(tint)); return }
        let g = NSBezierPath()
        for i in 1...3 {
            let o = CGFloat(i) * 5
            g.move(to: NSPoint(x: bounds.maxX - o, y: 2))
            g.line(to: NSPoint(x: bounds.maxX - 2, y: o))
        }
        g.lineWidth = 1.5
        g.stroke()
        (" \(title) " as NSString).draw(at: NSPoint(x: 3, y: bounds.maxY - 15), withAttributes: titleAttributes(tint))
    }

    private func titleAttributes(_ tint: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: NSColor.black, .backgroundColor: tint]
    }

    override func mouseDown(with event: NSEvent) {
        guard editing, let w = window else { return }
        let p = convert(event.locationInWindow, from: nil)
        resizing = resizable && p.x > bounds.maxX - grip && p.y < grip
        startMouse = NSEvent.mouseLocation
        startFrame = w.frame
        onSelect?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard editing, let w = window else { return }
        let m = NSEvent.mouseLocation
        let dx = m.x - startMouse.x, dy = m.y - startMouse.y
        var f = startFrame
        if resizing {
            f.size.width = max(40, startFrame.width + dx)
            f.size.height = max(20, startFrame.height - dy)
            f.origin.y = startFrame.maxY - f.height
        } else {
            f.origin.x += dx
            f.origin.y += dy
        }
        w.setFrame(f, display: true)
    }

    override func mouseUp(with event: NSEvent) {
        guard editing else {
            if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
            return
        }
        if window?.frame != startFrame { onFrameCommitted?() }
    }
}

final class GkletWindow: NSWindow {
    var editing = false
    override var canBecomeKey: Bool { editing }
    override var canBecomeMain: Bool { false }
}

// MARK: - Gklet

@MainActor
final class Gklet {
    var config: GkletConfig
    let index: Int
    let window: GkletWindow
    private let container = NSView()
    private let label = NSTextField(labelWithString: "…")
    private let imageView = NSImageView()
    private let overlay = EditOverlay()
    private var timer: Timer?
    private var running = false
    private var output = "…"
    /// Size the output needs, with autoSize; nil = use width/height from the config.
    private var fittedSize: NSSize?
    weak var controller: AppController?

    /// Resting levels: just behind the Finder's desktop icons (above the wallpaper), or just above them.
    /// Behind the icons, the Finder's desktop receives all clicks – click actions then work while peeking.
    static let behindIconsLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    static let aboveIconsLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    var restingLevel: NSWindow.Level {
        (config.aboveIcons ?? controller?.appConfig.aboveIcons ?? false) ? Gklet.aboveIconsLevel : Gklet.behindIconsLevel
    }

    init(config: GkletConfig, index: Int, controller: AppController) {
        self.config = config
        self.index = index
        self.controller = controller
        window = GkletWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = restingLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false

        container.wantsLayer = true
        window.contentView = container

        label.isSelectable = false
        label.lineBreakMode = .byClipping
        label.maximumNumberOfLines = 0
        label.cell?.wraps = false
        imageView.imageScaling = .scaleProportionallyUpOrDown
        // the image adapts to the Gklet's size, never the other way round
        for o in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
            imageView.setContentCompressionResistancePriority(.defaultLow, for: o)
            imageView.setContentHuggingPriority(.defaultLow, for: o)
        }

        overlay.onFrameCommitted = { [weak self] in self?.commitFrame() }
        overlay.onClick = { [weak self] in self?.runClickAction() }
        overlay.onSelect = { [weak self] in
            guard let self else { return }
            self.controller?.select(self)
        }

        applyConfig()
        setEditing(false)
        start()
    }

    var isImage: Bool { (config.type ?? "shell").lowercased() == "image" }
    var autoSizes: Bool { (config.autoSize ?? false) && !isImage }
    var displayName: String { config.name ?? "Gklet \(index + 1)" }
    static let margin: Double = 24

    func applyConfig() {
        let c = config
        overlay.title = displayName
        container.layer?.backgroundColor = parseColor(c.background, fallback: .clear).cgColor
        container.layer?.cornerRadius = CGFloat(c.cornerRadius ?? 0)
        container.subviews.forEach { $0.removeFromSuperview() }

        let pad = CGFloat(c.padding ?? 0)
        let content: NSView = isImage ? imageView : label
        container.layer?.masksToBounds = isImage   // rounded corners also clip pictures
        content.translatesAutoresizingMaskIntoConstraints = false
        overlay.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        container.addSubview(overlay)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: pad),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -pad),
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: pad),
            content.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -pad),
            overlay.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            overlay.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            overlay.topAnchor.constraint(equalTo: container.topAnchor),
            overlay.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        if isImage {
            imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -pad).isActive = true
        }
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        label.font = makeFont(c)
        label.textColor = parseColor(c.color, fallback: .white)
        switch (c.align ?? "left").lowercased() {
        case "center": label.alignment = .center; imageView.imageAlignment = .alignCenter
        case "right": label.alignment = .right; imageView.imageAlignment = .alignRight
        default: label.alignment = .left; imageView.imageAlignment = .alignLeft
        }
        overlay.resizable = !autoSizes
        if !autoSizes { fittedSize = nil }
        render()
        if c.shadow ?? false {
            let s = NSShadow()
            s.shadowColor = NSColor.black.withAlphaComponent(0.7)
            s.shadowBlurRadius = 4
            s.shadowOffset = NSSize(width: 0, height: -1)
            label.shadow = s
        } else {
            label.shadow = nil
        }
        layout()
    }

    /// Display from the config; if it is missing (disconnected), the main display is used.
    var targetScreen: NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        let i = config.screen ?? 0
        return screens.indices.contains(i) ? screens[i] : screens[0]
    }

    func layout() {
        guard let scr = targetScreen else { return }
        let vf = scr.visibleFrame
        // with autoSize the output decides – but never larger than the screen
        let w = min(fittedSize?.width ?? CGFloat(config.width), vf.width)
        let h = min(fittedSize?.height ?? CGFloat(config.height), vf.height)
        let a = Anchor(rawValue: config.anchor ?? "") ?? .topLeft
        let f = a.frame(x: CGFloat(config.x), y: CGFloat(config.y), w: w, h: h, in: vf)
        window.setFrame(clamp(f, to: vf), display: true)
    }

    func start() {
        timer?.invalidate()
        refresh()
        let interval = config.interval ?? 10
        if interval > 0 {
            let t = Timer(timeInterval: max(0.5, interval), repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            t.tolerance = min(1, interval * 0.1)
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        window.orderFrontRegardless()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        window.orderOut(nil)
    }

    func refresh() {
        guard !running, let ctl = controller else { return }
        if isImage {
            guard let src = config.path, !src.isEmpty else { return }
            running = true
            loadPicture(src, timeout: config.timeout ?? 15) { [weak self] img in
                guard let self else { return }
                self.running = false
                if let img { self.imageView.image = img }
            }
        } else {
            guard let cmd = config.command, !cmd.isEmpty else { return }
            running = true
            runShell(cmd, shell: ctl.shell, path: ctl.searchPath, timeout: config.timeout ?? 10) { [weak self] out in
                guard let self else { return }
                self.running = false
                if self.output != out {
                    self.output = out
                    self.render()
                }
            }
        }
    }

    /// Renders the output with font, color, alignment and ANSI codes.
    private func render() {
        let base = parseColor(config.color, fallback: .white)
        let styles = config.lineStyles ?? []
        label.attributedStringValue = ansiAttributed(
            output, font: makeFont(config), color: base, alignment: label.alignment,
            lineFonts: styles.map { makeFont(name: $0.font ?? config.font, size: $0.fontSize ?? config.fontSize,
                                             weight: $0.fontWeight ?? config.fontWeight) },
            lineColors: styles.map { $0.color.map { parseColor($0, fallback: base) } },
            lineSpacesBefore: styles.contains { $0.spaceBefore != nil } ? styles.map { CGFloat($0.spaceBefore ?? 0) } : [])
        fitToOutput()
    }

    /// autoSize: grows and shrinks the window to the output; the anchored edge stays where it is.
    private func fitToOutput() {
        guard autoSizes, let cell = label.cell else { return }
        let pad = CGFloat(config.padding ?? 0) * 2
        let text = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: 10_000, height: 10_000))
        let size = NSSize(width: max(ceil(text.width) + pad, 30), height: max(ceil(text.height) + pad, 16))
        guard size != fittedSize else { return }
        fittedSize = size
        layout()
    }

    func setSelected(_ on: Bool) { overlay.selected = on }


    /// Brings the Gklet in front of all windows: fade in and grow gently from 94 % to 100 %.
    func beginPeek(delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.controller?.peekActive == true else { return }
            let w = self.window
            w.alphaValue = 0
            w.level = AppController.peekLevel
            // a window shadow only looks good around a background box; on transparent
            // Gklets macOS would trace every glyph and draw dark blobs around the text
            w.hasShadow = parseColor(self.config.background, fallback: .clear).alphaComponent > 0.05
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.32
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                w.animator().alphaValue = 1
            }
            if let layer = self.container.layer {
                let b = layer.bounds
                var t = CATransform3DMakeTranslation(b.midX, b.midY, 0)
                t = CATransform3DScale(t, 0.94, 0.94, 1)
                t = CATransform3DTranslate(t, -b.midX, -b.midY, 0)
                let a = CABasicAnimation(keyPath: "transform")
                a.fromValue = NSValue(caTransform3D: t)
                a.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                a.duration = 0.42
                a.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1.0)
                layer.add(a, forKey: "peek")
            }
            w.invalidateShadow()
        }
    }

    /// Fades the Gklet out and puts it back on the desktop.
    func endPeek() {
        let w = window
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            w.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.controller?.peekActive != true else { return }
                w.hasShadow = false
                w.level = w.editing ? AppController.peekLevel : self.restingLevel
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.25
                    w.animator().alphaValue = 1
                }
            }
        })
    }

    var hasClickAction: Bool { !(config.onClick ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    private func runClickAction() {
        guard let cmd = config.onClick, hasClickAction, let ctl = controller else { return }
        runShell(cmd, shell: ctl.shell, path: ctl.searchPath, timeout: 30) { _ in }
    }

    /// Sets one of the nine anchors with the default margin from the edge.
    func setAnchor(_ a: Anchor) {
        config.anchor = a.rawValue
        config.x = a.col == 1 ? 0 : Gklet.margin
        config.y = a.row == 1 ? 0 : Gklet.margin
        layout()
    }

    func setAlign(_ align: String) {
        config.align = align
        applyConfig()
    }

    func setEditing(_ on: Bool) {
        window.editing = on
        overlay.editing = on
        window.ignoresMouseEvents = !on && !hasClickAction
        overlay.clickable = hasClickAction
        window.level = on ? AppController.peekLevel : restingLevel
        window.orderFrontRegardless()
    }

    /// After moving/resizing: determine the display and the nearest anchor.
    private func commitFrame() {
        let f = window.frame
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let center = NSPoint(x: f.midX, y: f.midY)
        let idx = screens.firstIndex { $0.frame.contains(center) }
            ?? screens.firstIndex { $0 == targetScreen } ?? 0
        let vf = screens[idx].visibleFrame
        let a = Anchor.nearest(to: f, in: vf)
        let off = a.offsets(of: f, in: vf)
        config.anchor = a.rawValue
        config.screen = idx == 0 ? nil : idx
        config.x = off.x
        config.y = off.y
        config.width = Double(f.width.rounded())
        config.height = Double(f.height.rounded())
        controller?.gkletChanged(self)
    }
}

// MARK: - Position panel (edit mode only)

final class FlippedView: NSView { override var isFlipped: Bool { true } }

@MainActor
final class PositionPanel: NSPanel, NSWindowDelegate {
    var onAnchor: ((Anchor) -> Void)?
    var onAlign: ((String) -> Void)?
    var onAboveIcons: ((Bool) -> Void)?
    var onAutoSize: ((Bool) -> Void)?
    var onDone: (() -> Void)?
    var onNew: (() -> Void)?
    var onEditConfig: (() -> Void)?
    var onRefresh: (() -> Void)?
    private var anchorButtons: [NSButton] = []
    private let nameLabel = NSTextField(labelWithString: "")
    private let alignControl = NSSegmentedControl()
    private let clickableBox = NSButton(checkboxWithTitle: L("Directly clickable"), target: nil, action: nil)
    private let autoSizeBox = NSButton(checkboxWithTitle: L("Size follows output"), target: nil, action: nil)
    static let aligns = ["left", "center", "right"]

    init() {
        let W: CGFloat = 240, H: CGFloat = 318
        super.init(contentRect: NSRect(x: 0, y: 0, width: W, height: H),
                   styleMask: [.titled, .closable, .utilityWindow, .hudWindow, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = L("Gklet Position")
        isFloatingPanel = true
        level = AppController.panelLevel
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        delegate = self

        let v = FlippedView(frame: NSRect(x: 0, y: 0, width: W, height: H))
        contentView = v
        let gridW: CGFloat = 180, left = (W - gridW) / 2

        nameLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail
        nameLabel.frame = NSRect(x: 12, y: 12, width: W - 24, height: 18)
        v.addSubview(nameLabel)

        v.addSubview(caption(L("Position on screen"), y: 42, x: left, w: gridW))
        let bw: CGFloat = 56, bh: CGFloat = 34, gap: CGFloat = 6
        for a in Anchor.allCases {
            let b = NSButton(image: NSImage(systemSymbolName: a.symbol, accessibilityDescription: a.title)!,
                             target: self, action: #selector(anchorClicked(_:)))
            b.bezelStyle = .smallSquare
            b.setButtonType(.pushOnPushOff)
            b.tag = Anchor.allCases.firstIndex(of: a)!
            b.toolTip = a.title
            b.frame = NSRect(x: left + CGFloat(a.col) * (bw + gap), y: 62 + CGFloat(a.row) * (bh + gap),
                             width: bw, height: bh)
            v.addSubview(b)
            anchorButtons.append(b)
        }

        v.addSubview(caption(L("Text alignment"), y: 190, x: left, w: gridW))
        alignControl.segmentCount = 3
        alignControl.trackingMode = .selectOne
        for (i, (sym, tip)) in [("text.alignleft", L("Align left")), ("text.aligncenter", L("Center text")),
                                ("text.alignright", L("Align right"))].enumerated() {
            alignControl.setImage(NSImage(systemSymbolName: sym, accessibilityDescription: tip), forSegment: i)
            alignControl.setToolTip(tip, forSegment: i)
            alignControl.setWidth((gridW - 8) / 3, forSegment: i)
        }
        alignControl.target = self
        alignControl.action = #selector(alignChanged(_:))
        alignControl.frame = NSRect(x: left, y: 210, width: gridW, height: 26)

        // clickable = rests above the desktop icons; only meaningful with an onClick action
        clickableBox.target = self
        clickableBox.action = #selector(clickableChanged(_:))
        clickableBox.font = .systemFont(ofSize: 11)
        clickableBox.frame = NSRect(x: left - 2, y: 246, width: gridW + 20, height: 18)
        v.addSubview(clickableBox)
        autoSizeBox.target = self
        autoSizeBox.action = #selector(autoSizeChanged(_:))
        autoSizeBox.font = .systemFont(ofSize: 11)
        autoSizeBox.frame = NSRect(x: left - 2, y: 268, width: gridW + 20, height: 18)
        v.addSubview(autoSizeBox)
        v.addSubview(alignControl)

        let hint = NSTextField(wrappingLabelWithString:
            L("Click a Gklet, then choose a position. Drag to fine-tune. Esc ends edit mode."))
        hint.font = .systemFont(ofSize: 10.5)
        hint.textColor = .secondaryLabelColor
        // compute the height from the text so nothing gets cut off
        let hintH = ceil(hint.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: gridW, height: 1000)).height)
        hint.frame = NSRect(x: left, y: 296, width: gridW, height: hintH)
        v.addSubview(hint)

        let done = NSButton(title: L("Done"), target: self, action: #selector(doneClicked))
        done.bezelStyle = .rounded
        done.keyEquivalent = "\r"
        // buttons, one per row: New Gklet, Reload Gklets, Edit config.json – then Done
        let new = NSButton(title: L("New Gklet …"), target: self, action: #selector(newClicked))
        new.bezelStyle = .rounded
        new.frame = NSRect(x: 12, y: hint.frame.maxY + 10, width: W - 24, height: 26)
        v.addSubview(new)
        let reload = NSButton(title: L("Reload Gklets"), target: self, action: #selector(refreshClicked))
        reload.bezelStyle = .rounded
        reload.toolTip = L("Reloads config.json and runs every Gklet again")
        reload.frame = NSRect(x: 12, y: new.frame.maxY + 6, width: W - 24, height: 26)
        v.addSubview(reload)

        let edit = NSButton(title: L("Edit config.json …"), target: self, action: #selector(editConfigClicked))
        edit.bezelStyle = .rounded
        edit.frame = NSRect(x: 12, y: reload.frame.maxY + 6, width: W - 24, height: 26)
        v.addSubview(edit)

        done.frame = NSRect(x: W - 92, y: edit.frame.maxY + 10, width: 80, height: 26)
        v.addSubview(done)
        let contentH = done.frame.maxY + 12

        setFrameAutosaveName("GkletPositionPanel")
        if !setFrameUsingName("GkletPositionPanel") { center() }
        // keep the saved position, but always reset the size (top edge stays put)
        let top = frame.maxY
        setContentSize(NSSize(width: W, height: contentH))
        setFrameTopLeftPoint(NSPoint(x: frame.minX, y: top))
        _ = H
        show(for: nil)
    }

    private func caption(_ text: String, y: CGFloat, x: CGFloat, w: CGFloat) -> NSTextField {
        let t = NSTextField(labelWithString: text)
        t.font = .systemFont(ofSize: 11, weight: .medium)
        t.textColor = .secondaryLabelColor
        t.frame = NSRect(x: x, y: y, width: w, height: 16)
        return t
    }

    /// Shows the settings of the selected Gklet (or disables everything).
    func show(for g: Gklet?) {
        nameLabel.stringValue = g?.displayName ?? L("No Gklet selected")
        nameLabel.textColor = g == nil ? .secondaryLabelColor : .labelColor
        let current = g.flatMap { Anchor(rawValue: $0.config.anchor ?? "") }
        for (i, b) in anchorButtons.enumerated() {
            b.isEnabled = g != nil
            b.state = (current.map { Anchor.allCases.firstIndex(of: $0) } == i) ? .on : .off
        }
        alignControl.isEnabled = g != nil
        if let g {
            alignControl.selectedSegment = PositionPanel.aligns.firstIndex(of: (g.config.align ?? "left").lowercased()) ?? 0
        } else {
            alignControl.selectedSegment = -1
        }
        autoSizeBox.isEnabled = g.map { !$0.isImage } ?? false
        autoSizeBox.state = g?.autoSizes == true ? .on : .off
        autoSizeBox.toolTip = g?.isImage == true
            ? L("Pictures keep the size you give them.")
            : L("The Gklet grows and shrinks with its output. Its anchored edge stays in place.")
        clickableBox.isEnabled = g?.hasClickAction == true
        clickableBox.state = (g.map { $0.restingLevel == Gklet.aboveIconsLevel } ?? false) ? .on : .off
        clickableBox.toolTip = g == nil || g!.hasClickAction
            ? L("Sits above the desktop icons so clicks reach it directly. Otherwise it is clickable only while peeking.")
            : L("This Gklet has no click action (onClick in config.json).")
    }

    @objc private func anchorClicked(_ sender: NSButton) { onAnchor?(Anchor.allCases[sender.tag]) }
    @objc private func alignChanged(_ sender: NSSegmentedControl) {
        guard sender.selectedSegment >= 0 else { return }
        onAlign?(PositionPanel.aligns[sender.selectedSegment])
    }
    @objc private func clickableChanged(_ sender: NSButton) { onAboveIcons?(sender.state == .on) }
    @objc private func autoSizeChanged(_ sender: NSButton) { onAutoSize?(sender.state == .on) }
    @objc private func doneClicked() { onDone?() }
    @objc private func newClicked() { onNew?() }
    @objc private func editConfigClicked() { onEditConfig?() }
    @objc private func refreshClicked() { onRefresh?() }
    func windowWillClose(_ notification: Notification) { onDone?() }
}

// MARK: - Peek (show all Gklets in front for a moment)

/// A parsed global shortcut such as "ctrl+opt+cmd+space".
struct HotKeySpec {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let menuKey: String
    let menuModifiers: NSEvent.ModifierFlags
    let display: String

    /// Key names refer to the key position on a US keyboard (on German keyboards only Y/Z differ).
    static let keys: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F,
        "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
        "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R,
        "s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
        "y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "space": kVK_Space, "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5,
        "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
    ]

    init?(_ text: String) {
        var carbon: UInt32 = 0
        var flags: NSEvent.ModifierFlags = []
        var key: String?
        for raw in text.lowercased().split(separator: "+") {
            switch raw.trimmingCharacters(in: .whitespaces) {
            case "ctrl", "control", "⌃": carbon |= UInt32(controlKey); flags.insert(.control)
            case "opt", "option", "alt", "⌥": carbon |= UInt32(optionKey); flags.insert(.option)
            case "cmd", "command", "⌘": carbon |= UInt32(cmdKey); flags.insert(.command)
            case "shift", "⇧": carbon |= UInt32(shiftKey); flags.insert(.shift)
            case let k: key = k
            }
        }
        guard let key, let code = HotKeySpec.keys[key], carbon != 0 else { return nil }
        keyCode = UInt32(code)
        carbonModifiers = carbon
        menuKey = key == "space" ? " " : (key.count == 1 ? key : "")
        menuModifiers = flags
        var d = ""
        if flags.contains(.control) { d += "⌃" }
        if flags.contains(.option) { d += "⌥" }
        if flags.contains(.shift) { d += "⇧" }
        if flags.contains(.command) { d += "⌘" }
        display = d + (key == "space" ? L("Space") : key.uppercased())
    }
}

/// System-wide shortcut via Carbon (works without accessibility permission).
final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?

    init?(_ spec: HotKeySpec) {
        var types = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        let me = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let hk = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
            if GetEventKind(event) == UInt32(kEventHotKeyPressed) { hk.onPress?() } else { hk.onRelease?() }
            return noErr
        }, 2, &types, me, &handler)
        guard status == noErr else { return nil }
        let id = EventHotKeyID(signature: OSType(0x4E52_444C), id: 1)   // 'NRDL'
        guard RegisterEventHotKey(spec.keyCode, spec.carbonModifiers, id, GetEventDispatcherTarget(), 0, &ref) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            handler = nil
            return nil
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}

/// Frosted, slightly darkened layer behind the Gklets while peeking. A click ends the peek.
final class PeekVeilView: NSVisualEffectView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
}

@MainActor
/// A picture filling the screen behind the Gklets while peeking ("wallpaper" or a picture file).
final class PeekPictureView: NSView {
    var onClick: (() -> Void)?
    init(frame: NSRect, image: NSImage) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contents = image
        layer?.contentsGravity = .resizeAspectFill
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
}

final class PeekVeil: NSWindow {
    /// picture = nil → frosted glass over the windows; otherwise this picture covers the windows
    init(screen: NSScreen, tint tintColor: NSColor, picture: NSImage? = nil, onClick: @escaping () -> Void) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = AppController.veilLevel
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        alphaValue = 0

        if let picture {
            let view = PeekPictureView(frame: NSRect(origin: .zero, size: screen.frame.size), image: picture)
            view.onClick = onClick
            let tint = NSView(frame: view.bounds)
            tint.wantsLayer = true
            tint.layer?.backgroundColor = tintColor.cgColor
            tint.autoresizingMask = [.width, .height]
            view.addSubview(tint)
            contentView = view
            setFrame(screen.frame, display: false)
            return
        }
        let blur = PeekVeilView(frame: NSRect(origin: .zero, size: screen.frame.size))
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.appearance = NSAppearance(named: .darkAqua)
        blur.onClick = onClick
        let tint = NSView(frame: blur.bounds)
        tint.wantsLayer = true
        tint.layer?.backgroundColor = tintColor.cgColor
        tint.autoresizingMask = [.width, .height]
        blur.addSubview(tint)
        contentView = blur
        setFrame(screen.frame, display: false)
    }
}

// MARK: - "New Gklet" dialog

/// Resizable window for creating a Gklet: name, multi-line command (grows with the
/// window), interval and a "try it" preview. A template fills everything in; for picture
/// templates the command field holds the path or URL. Runs modally; `run()` returns true on "Create".
@MainActor
final class NewGkletPanel: NSPanel, NSWindowDelegate, NSTextFieldDelegate, NSTextViewDelegate {
    private let templates = GkletTemplate.bundled()
    private(set) var template: GkletTemplate?   // nil = own command
    private let templatePopup = NSPopUpButton()
    private let info = NSTextField(wrappingLabelWithString: "")
    private let cmdLabel = NSTextField(labelWithString: "")
    private let picture = NSImageView()
    private var tryCount = 0   // ignores the result of an older try
    private let nameField = NSTextField()
    private let intervalField = NSTextField()
    private let commandView: NSTextView
    private let commandScroll: NSScrollView
    private let preview = NSTextField(wrappingLabelWithString: "")
    private let tryButton = NSButton(title: L("Try It"), target: nil, action: nil)
    private let createButton = NSButton(title: L("Create"), target: nil, action: nil)
    private let shell: String, path: String
    private var accepted = false

    init(shell: String, path: String) {
        self.shell = shell
        self.path = path
        commandScroll = NSTextView.scrollableTextView()
        commandView = commandScroll.documentView as! NSTextView
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
                   styleMask: [.titled, .closable, .resizable],
                   backing: .buffered, defer: false)
        title = L("New Gklet")
        delegate = self
        isReleasedWhenClosed = false
        contentMinSize = NSSize(width: 460, height: 460)
        buildLayout()
        showTemplate()
        updateButtons()
        center()
    }

    var name: String {
        let n = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? L("New Gklet") : n
    }
    var command: String { commandView.string.trimmingCharacters(in: .whitespacesAndNewlines) }
    var interval: Double { max(0, Double(intervalField.stringValue.replacingOccurrences(of: ",", with: ".")) ?? 60) }

    func run() -> Bool {
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nameField)
        keepInFront(self)
        NSApp.runModal(for: self)
        orderOut(nil)
        return accepted && !command.isEmpty
    }

    // MARK: Layout

    private func buildLayout() {
        let v = NSView()
        contentView = v
        func label(_ text: String) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.alignment = .right
            return l
        }
        info.textColor = .secondaryLabelColor
        cmdLabel.alignment = .right
        templatePopup.addItem(withTitle: L("Own command"))
        if !templates.isEmpty { templatePopup.menu?.addItem(.separator()) }
        for (i, t) in templates.enumerated() {
            let mi = NSMenuItem(title: L(t.name), action: nil, keyEquivalent: "")
            mi.tag = i + 1   // 0 = own command
            templatePopup.menu?.addItem(mi)
        }
        templatePopup.target = self
        templatePopup.action = #selector(templateChosen)
        let templateLabel = label(L("Template:"))
        let nameLabel = label(L("Name:")), intervalLabel = label(L("Interval (s):"))
        nameField.placeholderString = L("e.g. Disk")
        intervalField.stringValue = "60"
        intervalField.delegate = self
        nameField.delegate = self

        // multi-line command editor: monospaced, no smart quotes/dashes (they break shell commands)
        commandView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        commandView.isRichText = false
        commandView.isAutomaticQuoteSubstitutionEnabled = false
        commandView.isAutomaticDashSubstitutionEnabled = false
        commandView.isAutomaticTextReplacementEnabled = false
        commandView.isAutomaticSpellingCorrectionEnabled = false
        commandView.isContinuousSpellCheckingEnabled = false
        commandView.allowsUndo = true
        commandView.textContainerInset = NSSize(width: 4, height: 4)
        commandView.delegate = self
        commandScroll.borderType = .bezelBorder
        commandScroll.hasVerticalScroller = true
        let cmdHint = NSTextField(labelWithString: L("Multiple lines allowed · enlarge the window for more room"))
        cmdHint.font = .systemFont(ofSize: 10.5)
        cmdHint.textColor = .tertiaryLabelColor

        tryButton.target = self
        tryButton.action = #selector(tryCommand)
        tryButton.bezelStyle = .rounded

        let box = NSBox()
        box.boxType = .custom
        box.borderColor = .separatorColor
        box.fillColor = NSColor.black.withAlphaComponent(0.06)
        box.cornerRadius = 6
        box.contentViewMargins = NSSize(width: 8, height: 6)
        preview.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        preview.textColor = .secondaryLabelColor
        preview.lineBreakMode = .byWordWrapping
        preview.stringValue = L("Click “Try It” to see the command’s output here.")
        preview.frame = box.contentView!.bounds
        preview.autoresizingMask = [.width, .height]
        box.contentView?.addSubview(preview)
        picture.imageScaling = .scaleProportionallyDown
        picture.frame = box.contentView!.bounds
        picture.autoresizingMask = [.width, .height]
        for o in [NSLayoutConstraint.Orientation.horizontal, .vertical] {   // never let a big picture resize the window
            picture.setContentCompressionResistancePriority(.defaultLow, for: o)
        }
        box.contentView?.addSubview(picture)

        let cancel = NSButton(title: L("Cancel"), target: self, action: #selector(cancelClicked))
        cancel.keyEquivalent = "\u{1b}"
        createButton.target = self
        createButton.action = #selector(createClicked)
        createButton.keyEquivalent = "\r"

        let all: [NSView] = [templateLabel, templatePopup, info, nameLabel, nameField, cmdLabel, commandScroll, cmdHint,
                             intervalLabel, intervalField, tryButton, box, cancel, createButton]
        all.forEach { $0.translatesAutoresizingMaskIntoConstraints = false; v.addSubview($0) }

        let m: CGFloat = 20, labelW: CGFloat = 92
        NSLayoutConstraint.activate([
            templateLabel.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: m),
            templateLabel.widthAnchor.constraint(equalToConstant: labelW),
            templateLabel.firstBaselineAnchor.constraint(equalTo: templatePopup.firstBaselineAnchor),
            templatePopup.topAnchor.constraint(equalTo: v.topAnchor, constant: 18),
            templatePopup.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            templatePopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),

            // room for two lines, so the fields below don't jump between templates
            info.topAnchor.constraint(equalTo: templatePopup.bottomAnchor, constant: 8),
            info.heightAnchor.constraint(greaterThanOrEqualToConstant: 32),
            info.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            info.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -m),

            nameLabel.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: m),
            nameLabel.widthAnchor.constraint(equalToConstant: labelW),
            nameField.leadingAnchor.constraint(equalTo: nameLabel.trailingAnchor, constant: 8),
            nameField.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -m),
            nameField.topAnchor.constraint(equalTo: info.bottomAnchor, constant: 10),
            nameLabel.firstBaselineAnchor.constraint(equalTo: nameField.firstBaselineAnchor),

            cmdLabel.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: m),
            cmdLabel.widthAnchor.constraint(equalToConstant: labelW),
            commandScroll.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            commandScroll.trailingAnchor.constraint(equalTo: nameField.trailingAnchor),
            commandScroll.topAnchor.constraint(equalTo: nameField.bottomAnchor, constant: 10),
            commandScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 60),
            cmdLabel.topAnchor.constraint(equalTo: commandScroll.topAnchor, constant: 4),
            cmdHint.leadingAnchor.constraint(equalTo: commandScroll.leadingAnchor),
            cmdHint.topAnchor.constraint(equalTo: commandScroll.bottomAnchor, constant: 3),

            intervalLabel.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: m),
            intervalLabel.widthAnchor.constraint(equalToConstant: labelW),
            intervalField.leadingAnchor.constraint(equalTo: nameField.leadingAnchor),
            intervalField.widthAnchor.constraint(equalToConstant: 70),
            intervalField.topAnchor.constraint(equalTo: cmdHint.bottomAnchor, constant: 10),
            intervalLabel.firstBaselineAnchor.constraint(equalTo: intervalField.firstBaselineAnchor),
            tryButton.leadingAnchor.constraint(equalTo: intervalField.trailingAnchor, constant: 12),
            tryButton.centerYAnchor.constraint(equalTo: intervalField.centerYAnchor),

            box.topAnchor.constraint(equalTo: intervalField.bottomAnchor, constant: 14),
            box.leadingAnchor.constraint(equalTo: v.leadingAnchor, constant: m),
            box.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -m),
            box.heightAnchor.constraint(equalToConstant: 120),

            createButton.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 16),
            createButton.trailingAnchor.constraint(equalTo: v.trailingAnchor, constant: -m),
            createButton.bottomAnchor.constraint(equalTo: v.bottomAnchor, constant: -m),
            createButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
            cancel.trailingAnchor.constraint(equalTo: createButton.leadingAnchor, constant: -12),
            cancel.centerYAnchor.constraint(equalTo: createButton.centerYAnchor),
            cancel.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
        ])
        // the command editor takes all extra height when the window is resized
        commandScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        info.setContentCompressionResistancePriority(.required, for: .vertical)
    }

    // MARK: Actions

    private func updateButtons() {
        tryButton.isEnabled = !command.isEmpty
        createButton.isEnabled = !command.isEmpty
    }

    func textDidChange(_ notification: Notification) { updateButtons() }
    func controlTextDidChange(_ obj: Notification) { updateButtons() }

    /// Tab moves to the next field instead of inserting a tab character.
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if selector == #selector(NSResponder.insertTab(_:)) { selectNextKeyView(nil); return true }
        if selector == #selector(NSResponder.insertBacktab(_:)) { selectPreviousKeyView(nil); return true }
        return false
    }

    @objc private func templateChosen() {
        let i = templatePopup.selectedTag() - 1
        choose(templates.indices.contains(i) ? templates[i] : nil)
    }

    /// Fills the fields from a template (nil = start over with an own command) and shows its output.
    func choose(_ t: GkletTemplate?) {
        template = t
        nameField.stringValue = t.map { L($0.name) } ?? ""
        commandView.string = t?.source ?? ""
        intervalField.stringValue = JSONLiteral.number(t?.config.interval ?? (t == nil ? 60 : 10))
        showTemplate()
        updateButtons()
        if t != nil { tryCommand() }
    }

    private func showTemplate() {
        info.stringValue = template.map { L($0.summary) }
            ?? L("Shows the output of a shell command on your desktop. You place and size it with the mouse afterwards.")
        cmdLabel.stringValue = template?.isImage == true ? L("Picture:") : L("Command:")
        tryCount += 1
        picture.image = nil
        preview.textColor = .secondaryLabelColor
        preview.stringValue = L("Click “Try It” to see the command’s output here.")
    }

    @objc private func tryCommand() {
        tryCount += 1
        let attempt = tryCount
        picture.image = nil
        preview.stringValue = L("running …")
        if template?.isImage == true {
            loadPicture(command, timeout: 15) { [weak self] img in
                guard let self, attempt == self.tryCount else { return }
                self.picture.image = img
                self.preview.stringValue = img == nil ? L("The picture could not be loaded.") : ""
            }
            return
        }
        runShell(command, shell: shell, path: path, timeout: template?.config.timeout ?? 10) { [weak self] out in
            guard let self, attempt == self.tryCount else { return }
            let lines = out.split(separator: "\n", omittingEmptySubsequences: false)
            let shown = lines.prefix(7).joined(separator: "\n") + (lines.count > 7 ? "\n…" : "")
            let plain = sgrRegex.stringByReplacingMatches(in: shown, range: NSRange(shown.startIndex..., in: shown), withTemplate: "")
            self.preview.textColor = .labelColor
            self.preview.lineBreakMode = .byClipping   // keep columns of command output aligned
            self.preview.stringValue = plain.isEmpty ? L("(no output)") : plain
        }
    }

    @objc private func createClicked() {
        guard !command.isEmpty else { return }
        accepted = true
        NSApp.stopModal()
    }

    @objc private func cancelClicked() { NSApp.stopModal() }
    func windowWillClose(_ notification: Notification) { NSApp.stopModal() }
}

// MARK: - Menu bar icon

/// The app icon in miniature: a window with a ">_" prompt and a small bar chart.
/// Template image, so macOS tints it for light and dark menu bars. `filled` = peek is active.
func menuBarIcon(filled: Bool) -> NSImage {
    let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.set()
        let frame = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 2.5, width: 15, height: 13), xRadius: 3.5, yRadius: 3.5)
        frame.lineWidth = 1.4
        if filled {
            frame.fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut   // cut the symbols out
        } else {
            frame.stroke()
        }
        let prompt = NSBezierPath()
        prompt.move(to: NSPoint(x: 4.3, y: 11.2))
        prompt.line(to: NSPoint(x: 6.9, y: 9))
        prompt.line(to: NSPoint(x: 4.3, y: 6.8))
        prompt.move(to: NSPoint(x: 7.9, y: 6.4))
        prompt.line(to: NSPoint(x: 9.6, y: 6.4))
        prompt.lineWidth = 1.5
        prompt.lineCapStyle = .round
        prompt.lineJoinStyle = .round
        prompt.stroke()
        for (i, h) in [3.0, 6.0, 4.5].enumerated() {
            NSBezierPath(roundedRect: NSRect(x: 11.0 + Double(i) * 1.7, y: 5.6, width: 1.1, height: h),
                         xRadius: 0.55, yRadius: 0.55).fill()
        }
        return true
    }
    img.isTemplate = true
    img.accessibilityDescription = "Gklets"
    return img
}

// MARK: - App

@MainActor
final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    var appConfig = AppConfig(shell: nil, path: nil, gklets: [])
    var gklets: [Gklet] = []
    var editing = false
    var selected: Gklet?
    lazy var settingsWindow: SettingsWindow = {
        let w = SettingsWindow()
        w.onEditConfig = { [weak self] in self?.editConfig() }
        w.onRevealConfig = { [weak self] in self?.revealConfig() }
        w.onToggleLogin = { [weak self] in self?.toggleLogin() }
        w.updater = updater
        return w
    }()
    let updater = UpdateChecker()

    var launchesAtLogin: Bool { FileManager.default.fileExists(atPath: Paths.launchAgent.path) }

    @objc func openSettings() {
        settingsWindow.refresh(loginEnabled: launchesAtLogin)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow.makeKeyAndOrderFront(nil)
    }

    lazy var panel: PositionPanel = {
        let p = PositionPanel()
        p.onAnchor = { [weak self] a in self?.chooseAnchor(a) }
        p.onAlign = { [weak self] al in self?.chooseAlign(al) }
        p.onAboveIcons = { [weak self] on in self?.chooseAboveIcons(on) }
        p.onAutoSize = { [weak self] on in self?.chooseAutoSize(on) }
        p.onDone = { [weak self] in if self?.editing == true { self?.toggleEditing() } }
        p.onNew = { [weak self] in self?.newGklet() }
        p.onRefresh = { [weak self] in self?.reload() }
        // config changes are not picked up while editing, and the editor would sit behind
        // the edit-mode background – so leave edit mode first
        p.onEditConfig = { [weak self] in
            if self?.editing == true { self?.toggleEditing() }
            self?.editConfig()
        }
        return p
    }()
    var lastModDate: Date?
    var lastError: String?
    var watchTimer: Timer?

    // Peek state
    static let veilLevel = NSWindow.Level(rawValue: 20)   // above normal and floating windows, below the menu bar
    static let peekLevel = NSWindow.Level(rawValue: 21)      // Gklets while peeking and in edit mode
    static let panelLevel = NSWindow.Level(rawValue: 22)     // position panel in edit mode
    static let dialogLevel = NSWindow.Level(rawValue: 23)    // dialogs opened from edit mode, alerts
    var peekActive = false
    var peekTimer: Timer?
    var veils: [PeekVeil] = []
    var hotKey: HotKey?
    var hotKeySpec: HotKeySpec?
    var registeredHotKey: String?
    var hotKeyDownAt: Date?
    var hotKeyEndsPeek = false
    var peekSeconds: Double { appConfig.peekSeconds ?? 2 }
    var peekVeil: Double { min(max(appConfig.peekVeil ?? 0.5, 0), 1) }

    var shell: String { appConfig.shell ?? "/bin/zsh" }
    var searchPath: String { appConfig.path ?? "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin" }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // single instance: if one is already running, quit quietly (exit 0 → launchd does not restart)
        if Paths.override == nil, let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id)
               .contains(where: { $0 != NSRunningApplication.current }) {
            exit(0)
        }
        ensureConfigExists()
        setupStatusItem()
        loadConfig(showErrors: true)
        updater.onChange = { [weak self] in self?.settingsWindow.refreshUpdates() }
        updater.start()

        // watch the config file (editors often save atomically → poll the mtime)
        watchTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForChanges() }
        }

        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.gklets.forEach { $0.refresh() } }
        }
        // Esc leaves edit mode (but not while a dialog such as "New Gklet" is open)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == UInt16(kVK_Escape) else { return event }
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.editing, NSApp.modalWindow == nil else { return false }
                self.toggleEditing()
                return true
            }
            return handled ? nil : event
        }
        // remote control (e.g. from Shortcuts/Terminal): toggle edit mode or reload
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: Notification.Name("at.local.gklets.toggleEdit"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.toggleEditing() }
        }
        dnc.addObserver(forName: Notification.Name("at.local.gklets.reload"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        dnc.addObserver(forName: Notification.Name("at.local.gklets.peek"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.peekNow() }
        }
        dnc.addObserver(forName: Notification.Name("at.local.gklets.new"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.newGklet() }
        }
        dnc.addObserver(forName: Notification.Name("at.local.gklets.settings"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.openSettings() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.gklets.forEach { $0.layout() } }
        }
    }

    /// On first launch, creates the folder, default scripts and example config.
    /// Existing files are never overwritten.
    func ensureConfigExists() {
        let fm = FileManager.default
        migrateFromPredecessors()
        // bundled scripts and sample images; files that are missing are added, existing ones stay untouched
        for (folder, target, executable) in [("scripts", Paths.scripts, true), ("images", Paths.images, false)] {
            try? fm.createDirectory(at: target, withIntermediateDirectories: true)
            guard let bundled = Bundle.main.resourceURL?.appendingPathComponent(folder),
                  let files = try? fm.contentsOfDirectory(at: bundled, includingPropertiesForKeys: nil) else { continue }
            for src in files {
                let dst = target.appendingPathComponent(src.lastPathComponent)
                guard !fm.fileExists(atPath: dst.path) else { continue }
                try? fm.copyItem(at: src, to: dst)
                if executable { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst.path) }
            }
        }
        if !fm.fileExists(atPath: Paths.config.path) {
            // bundled, commented example config; {{SCRIPTS}} = folder of the default scripts
            let bundled = Bundle.main.url(forResource: "config", withExtension: "json")
                .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            let text = bundled?.replacingOccurrences(of: "{{SCRIPTS}}", with: Paths.scripts.path) ?? fallbackConfigJSON
            try? text.write(to: Paths.config, atomically: true, encoding: .utf8)
        }
    }

    /// One-time migration from the predecessors "Nurdlets" (~/.config/nurdlets) and
    /// "Geeklets" (~/.config/geeklets), newest first. The old folder is kept as a backup.
    func migrateFromPredecessors() {
        let fm = FileManager.default
        guard Paths.override == nil, !fm.fileExists(atPath: Paths.dir.path) else { return }
        for old in ["nurdlets", "geeklets"] {
            let dir = fm.homeDirectoryForCurrentUser.appendingPathComponent(".config/\(old)", isDirectory: true)
            guard fm.fileExists(atPath: dir.appendingPathComponent("config.json").path) else { continue }
            do {
                try fm.createDirectory(at: Paths.dir.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fm.copyItem(at: dir, to: Paths.dir)
                var text = try String(contentsOf: Paths.config, encoding: .utf8)
                text = text.replacingOccurrences(of: "\"\(old)\"", with: "\"gklets\"")
                           .replacingOccurrences(of: "/.config/\(old)/", with: "/.config/gklets/")
                // rename the app in comments only (names the user gave their widgets stay untouched)
                let oldName = old.prefix(1).uppercased() + old.dropFirst()          // e.g. "Nurdlets"
                let oldSingular = String(oldName.dropLast())                       // e.g. "Nurdlet"
                func renamed(_ c: Substring) -> String {
                    c.replacingOccurrences(of: oldName, with: "Gklets").replacingOccurrences(of: oldSingular, with: "Gklet")
                }
                text = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
                    if line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { return renamed(line) }
                    if let r = line.range(of: "   // ") { return String(line[..<r.upperBound]) + renamed(line[r.upperBound...]) }
                    return String(line)
                }.joined(separator: "\n")
                try text.write(to: Paths.config, atomically: true, encoding: .utf8)
                // update the names in the copied scripts' comments, too
                let scripts = (try? fm.contentsOfDirectory(at: Paths.scripts, includingPropertiesForKeys: nil)) ?? []
                for f in scripts where f.pathExtension == "sh" {
                    if let t = try? String(contentsOf: f, encoding: .utf8) {
                        try? t.replacingOccurrences(of: old.prefix(1).uppercased() + old.dropFirst(), with: "Gklets")
                            .write(to: f, atomically: true, encoding: .utf8)
                    }
                }
            } catch {
                alert(L("Importing the old configuration"),
                      String(format: L("~/.config/%@ could not be imported: %@"), old, error.localizedDescription))
            }
            return
        }
    }

    func modDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: Paths.config.path))?[.modificationDate] as? Date
    }

    func checkForChanges() {
        guard !editing, let d = modDate(), d != lastModDate else { return }
        loadConfig(showErrors: false)
    }

    func loadConfig(showErrors: Bool) {
        lastModDate = modDate()
        do {
            let data = try Data(contentsOf: Paths.config)
            let decoder = JSONDecoder()
            decoder.allowsJSON5 = true   // comments and trailing commas are allowed in config.json
            appConfig = try decoder.decode(AppConfig.self, from: data)
            lastError = nil
            for i in migrateLegacyPositions() { saveGklet(i, keys: ["anchor", "x", "y"]) }
        } catch {
            let msg = describe(error)
            if showErrors || msg != lastError {
                lastError = msg
                alert(L("Error in config.json"), msg)
            }
            return
        }
        endPeek()
        peekPictureCache.removeAll()
        updateHotKey()
        gklets.forEach { $0.stop() }
        selected = nil
        gklets = appConfig.gklets.enumerated()
            .filter { $0.element.enabled ?? true }
            .map { Gklet(config: $0.element, index: $0.offset, controller: self) }
        if editing {
            gklets.forEach { $0.setEditing(true) }
            panel.show(for: nil)
        }
    }

    func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let c):
            return String(format: L("Invalid JSON: %@ %@"), c.debugDescription,
                          "\((c.underlyingError as NSError?)?.userInfo["NSDebugDescription"] ?? "")")
        case DecodingError.keyNotFound(let k, let c):
            return String(format: L("Required field “%@” is missing (%@)."), k.stringValue, pathString(c.codingPath))
        case DecodingError.typeMismatch(_, let c), DecodingError.valueNotFound(_, let c):
            return String(format: L("Wrong type at %@: %@"), pathString(c.codingPath), c.debugDescription)
        default:
            return error.localizedDescription
        }
    }

    func pathString(_ p: [CodingKey]) -> String {
        p.map { $0.intValue.map { "[\($0)]" } ?? ".\($0.stringValue)" }.joined()
    }

    /// Converts old configs (absolute x/y from the top left, no anchor) to anchors once.
    func migrateLegacyPositions() -> [Int] {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return [] }
        var changed: [Int] = []
        for i in appConfig.gklets.indices where appConfig.gklets[i].anchor == nil {
            var g = appConfig.gklets[i]
            let scr = screens.indices.contains(g.screen ?? 0) ? screens[g.screen ?? 0] : screens[0]
            let sf = scr.frame, vf = scr.visibleFrame
            let f = NSRect(x: sf.minX + g.x, y: sf.maxY - g.y - g.height, width: g.width, height: g.height)
            let a = Anchor.nearest(to: f, in: vf)
            let off = a.offsets(of: clamp(f, to: vf), in: vf)
            g.anchor = a.rawValue
            g.x = off.x
            g.y = off.y
            appConfig.gklets[i] = g
            changed.append(i)
        }
        return changed
    }

    func select(_ g: Gklet) {
        guard editing else { return }
        selected?.setSelected(false)
        selected = g
        g.setSelected(true)
        panel.show(for: g)
    }

    func chooseAnchor(_ a: Anchor) {
        guard let g = selected else { return }
        g.setAnchor(a)
        gkletChanged(g)
    }

    func chooseAlign(_ align: String) {
        guard let g = selected else { return }
        g.setAlign(align)
        gkletChanged(g)
    }

    /// Per-Gklet "aboveIcons": takes effect when edit mode ends (in edit mode all Gklets float).
    func chooseAboveIcons(_ on: Bool) {
        guard let g = selected, g.index < appConfig.gklets.count else { return }
        g.config.aboveIcons = on
        appConfig.gklets[g.index].aboveIcons = on
        saveGklet(g.index, keys: ["aboveIcons"])
        panel.show(for: g)
    }

    /// autoSize on: the size follows the output. Off: the current size stays (written as width/height).
    func chooseAutoSize(_ on: Bool) {
        guard let g = selected, g.index < appConfig.gklets.count else { return }
        let f = g.window.frame
        g.config.autoSize = on
        appConfig.gklets[g.index].autoSize = on
        var keys = ["autoSize"]
        if !on {
            g.config.width = Double(f.width.rounded())
            g.config.height = Double(f.height.rounded())
            appConfig.gklets[g.index].width = g.config.width
            appConfig.gklets[g.index].height = g.config.height
            keys += ["width", "height"]
        }
        saveGklet(g.index, keys: keys)
        g.applyConfig()
        panel.show(for: g)
    }

    /// Writes position, size, anchor and alignment of a Gklet back to the config.
    func gkletChanged(_ g: Gklet) {
        guard g.index < appConfig.gklets.count else { return }
        var c = appConfig.gklets[g.index]
        c.x = g.config.x
        c.y = g.config.y
        c.width = g.config.width
        c.height = g.config.height
        c.anchor = g.config.anchor
        c.screen = g.config.screen
        c.align = g.config.align
        appConfig.gklets[g.index] = c
        saveGklet(g.index, keys: ["anchor", "x", "y", "width", "height", "screen", "align"])
        if g === selected { panel.show(for: g) }
    }

    /// Writes the given fields of one Gklet back to config.json by patching the text,
    /// so comments and formatting survive. Falls back to rewriting the whole file.
    func saveGklet(_ i: Int, keys: [String]) {
        guard i < appConfig.gklets.count,
              let text = try? String(contentsOf: Paths.config, encoding: .utf8) else { return saveConfig() }
        let c = appConfig.gklets[i]
        var patcher = ConfigPatcher(text)
        for key in keys {
            var json: String?
            var insert = true
            switch key {
            case "x": json = JSONLiteral.number(c.x)
            case "y": json = JSONLiteral.number(c.y)
            case "width": json = JSONLiteral.number(c.width)
            case "height": json = JSONLiteral.number(c.height)
            case "anchor": json = c.anchor.map(JSONLiteral.string)
            case "align": json = c.align.map(JSONLiteral.string)
            case "enabled": json = JSONLiteral.bool(c.enabled ?? true)
            case "aboveIcons": json = c.aboveIcons.map(JSONLiteral.bool)
            case "autoSize": json = c.autoSize.map(JSONLiteral.bool)
            case "screen": json = String(c.screen ?? 0); insert = c.screen != nil
            default: break
            }
            guard let json else { continue }
            if !patcher.setGkletValue(index: i, key: key, json: json, insertIfMissing: insert) { return saveConfig() }
        }
        // sanity check: the patched file must still decode
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        guard (try? decoder.decode(AppConfig.self, from: Data(patcher.text.utf8))) != nil else { return saveConfig() }
        try? patcher.text.write(to: Paths.config, atomically: true, encoding: .utf8)
        lastModDate = modDate()
    }

    /// Last resort: rewrites the whole file (comments are lost, a backup is kept as config.json.bak).
    func saveConfig() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? enc.encode(appConfig) else { return }
        let backup = Paths.config.appendingPathExtension("bak")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: Paths.config, to: backup)
        try? data.write(to: Paths.config, options: .atomic)
        lastModDate = modDate()
    }

    // MARK: Menu

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = menuBarIcon(filled: false)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateToolTip()
    }

    /// Left click shows all Gklets; right click, ⌃-click or ⌥-click (and any click in edit mode) opens the menu.
    @objc func statusItemClicked() {
        let e = NSApp.currentEvent
        let wantsMenu = editing || e?.type == .rightMouseUp
            || e?.modifierFlags.contains(.control) == true || e?.modifierFlags.contains(.option) == true
        if wantsMenu { showMenu() } else { peekNow() }
    }

    func showMenu() {
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        // kept minimal on purpose: peek = click on the icon or the shortcut (see tooltip);
        // refresh, new Gklet and editing config.json live in the edit-mode panel
        if let new = updater.available {
            menu.addItem(item(String(format: L("Update Available: Gklets %@ …"), new.version), #selector(showUpdate), ""))
            menu.addItem(.separator())
        }
        let edit = item(editing ? L("Stop Editing") : L("Edit Mode"), #selector(toggleEditing), "")
        edit.state = editing ? .on : .off
        menu.addItem(edit)
        menu.addItem(.separator())

        let header = NSMenuItem(title: "Gklets", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for (i, g) in appConfig.gklets.enumerated() {
            let mi = item(g.name ?? "Gklet \(i + 1)", #selector(toggleGklet(_:)), "")
            mi.tag = i
            mi.state = (g.enabled ?? true) ? .on : .off
            mi.indentationLevel = 1
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        menu.addItem(item(L("Settings …"), #selector(openSettings), ""))
        menu.addItem(.separator())
        menu.addItem(item(L("Quit Gklets"), #selector(quit), ""))
    }

    @objc func showUpdate() {
        if let new = updater.available { updater.announce(new) }
    }

    func item(_ title: String, _ sel: Selector, _ key: String) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        mi.target = self
        return mi
    }

    @objc func toggleEditing() {
        endPeek()
        editing.toggle()
        gklets.forEach { $0.setEditing(editing) }
        if editing {
            NSApp.activate(ignoringOtherApps: true)
            showVeils { [weak self] in   // clicking the background deselects
                self?.selected?.setSelected(false)
                self?.selected = nil
                self?.panel.show(for: nil)
            }
            panel.show(for: nil)
            panel.orderFrontRegardless()
        } else {
            selected?.setSelected(false)
            selected = nil
            panel.orderOut(nil)
            hideVeils()
        }
    }

    @objc func reload() { loadConfig(showErrors: true) }

    @objc func toggleGklet(_ sender: NSMenuItem) {
        let i = sender.tag
        guard i < appConfig.gklets.count else { return }
        appConfig.gklets[i].enabled = !(appConfig.gklets[i].enabled ?? true)
        saveGklet(i, keys: ["enabled"])
        loadConfig(showErrors: true)
    }

    /// Opens config.json in the app the user has set as default for .json files;
    /// falls back to the default text editor if no app is registered for JSON.
    @objc func editConfig() {
        if NSWorkspace.shared.urlForApplication(toOpen: Paths.config) != nil {
            NSWorkspace.shared.open(Paths.config)
        } else {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            p.arguments = ["-t", Paths.config.path]
            try? p.run()
        }
    }

    @objc func revealConfig() { NSWorkspace.shared.activateFileViewerSelecting([Paths.config]) }

    /// Launch at login via LaunchAgent: starts at login and restarts automatically after a crash.
    @objc func toggleLogin() {
        let fm = FileManager.default
        defer { settingsWindow.refresh(loginEnabled: launchesAtLogin) }
        if fm.fileExists(atPath: Paths.launchAgent.path) {
            try? fm.removeItem(at: Paths.launchAgent)
            return  // the running instance stays active until it quits
        }
        let exe = Bundle.main.executablePath ?? ""
        let plist: [String: Any] = [
            "Label": "at.local.gklets",
            "ProgramArguments": [exe],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        do {
            try fm.createDirectory(at: Paths.launchAgent.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: Paths.launchAgent)
        } catch {
            alert(L("Launch at Login"), String(format: L("The LaunchAgent could not be created: %@"), error.localizedDescription))
        }
    }

    // MARK: New Gklet

    @objc func newGklet() {
        endPeek()
        NSApp.activate(ignoringOtherApps: true)
        let panel = NewGkletPanel(shell: shell, path: searchPath)
        guard panel.run() else { return }
        let name = panel.name, command = panel.command, interval = panel.interval
        if let t = panel.template {
            addGklet(from: t, name: name, source: command, interval: interval)
            return
        }
        // run once to size the new Gklet to its output
        runShell(command, shell: shell, path: searchPath, timeout: 10) { [weak self] out in
            self?.addGklet(name: name, command: command, interval: interval, sample: out)
        }
    }

    /// Appends the new Gklet to config.json (comments preserved), reloads and opens edit mode with it selected.
    func addGklet(name: String, command: String, interval: Double, sample: String) {
        let plain = sgrRegex.stringByReplacingMatches(in: sample, range: NSRange(sample.startIndex..., in: sample), withTemplate: "")
        let lines = plain.split(separator: "\n", omittingEmptySubsequences: false)
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let charW = ("M" as NSString).size(withAttributes: [.font: font]).width
        let lineH = ceil(font.ascender - font.descender + font.leading) + 1
        let cols = lines.map(\.count).max() ?? 20
        let width = min(max(Double(CGFloat(cols) * charW) + 24, 200), 900).rounded()
        let height = min(max(Double(CGFloat(max(lines.count, 1)) * lineH) + 24, 44), 700).rounded()

        var c = GkletConfig(name: name, command: command, interval: interval,
                              x: 0, y: 0, width: width, height: height, anchor: Anchor.center.rawValue,
                              fontSize: 13, color: "#FFFFFFCC", background: "#00000055",
                              cornerRadius: 10, padding: 10)
        c.autoSize = true
        let fields = [
            "\"name\": \(JSONLiteral.string(name))",
            "\"command\": \(JSONLiteral.string(command))",
            "\"interval\": \(JSONLiteral.number(interval))",
            "\"anchor\": \"center\"",
            "\"x\": 0",
            "\"y\": 0",
            "\"width\": \(JSONLiteral.number(width))",
            "\"height\": \(JSONLiteral.number(height))",
            "\"autoSize\": true",
            "\"fontSize\": 13",
            "\"color\": \"#FFFFFFCC\"",
            "\"background\": \"#00000055\"",
            "\"cornerRadius\": 10",
            "\"padding\": 10",
        ]
        append(c) { $0.appendGklet(fields: fields) }
    }

    /// Adds a template with its own size and style, in the center of the screen.
    func addGklet(from t: GkletTemplate, name: String, source: String, interval: Double) {
        var c = t.config
        c.name = name
        if t.isImage { c.path = source } else { c.command = source }
        c.interval = interval
        c.anchor = Anchor.center.rawValue
        c.x = 0
        c.y = 0
        let index = appConfig.gklets.count
        append(c) { patcher in
            guard patcher.appendGklet(object: t.object, comment: "── Gklet: \(t.name) – \(t.summary)") else { return false }
            let values = [("name", JSONLiteral.string(name)),
                          (t.isImage ? "path" : "command", JSONLiteral.string(source)),
                          ("interval", JSONLiteral.number(interval)),
                          ("anchor", "\"center\""), ("x", "0"), ("y", "0")]
            return values.allSatisfy { patcher.setGkletValue(index: index, key: $0.0, json: $0.1) }
        }
    }

    /// Writes a new Gklet to config.json – as text via `patch`, so comments survive – and selects it in edit mode.
    private func append(_ c: GkletConfig, patch: (inout ConfigPatcher) -> Bool) {
        appConfig.gklets.append(c)
        let newIndex = appConfig.gklets.count - 1
        if let text = try? String(contentsOf: Paths.config, encoding: .utf8) {
            var patcher = ConfigPatcher(text)
            let decoder = JSONDecoder()
            decoder.allowsJSON5 = true
            if patch(&patcher),
               (try? decoder.decode(AppConfig.self, from: Data(patcher.text.utf8)))?.gklets.count == appConfig.gklets.count {
                try? patcher.text.write(to: Paths.config, atomically: true, encoding: .utf8)
            } else {
                saveConfig()
            }
        } else {
            saveConfig()
        }
        loadConfig(showErrors: true)
        if !editing { toggleEditing() }
        if let n = gklets.first(where: { $0.index == newIndex }) { select(n) }
    }

    // MARK: Peek

    /// Menu bar click / menu item / remote control: show all Gklets, or hide them if already shown.
    @objc func peekNow() {
        if peekActive { endPeek() } else { startPeek(hold: false) }
    }

    /// hold = true: stay in front until endPeek() (shortcut held down).
    func startPeek(hold: Bool) {
        guard !editing, !gklets.isEmpty else { return }
        peekTimer?.invalidate()
        peekTimer = nil
        if !peekActive {
            peekActive = true
            statusItem.button?.image = menuBarIcon(filled: true)
            showVeils { [weak self] in self?.endPeek() }
            for (i, n) in gklets.enumerated() { n.beginPeek(delay: Double(i) * 0.035) }
        }
        if !hold { schedulePeekEnd() }
    }

    /// Picture shown behind the Gklets while peeking, or nil for frosted glass ("windows").
    /// "wallpaper" = the desktop picture macOS reports (for moving or rotating wallpapers this may be
    /// a still or the default picture); anything else = a picture file.
    private var peekPictureCache: [String: NSImage] = [:]
    func peekPicture(for screen: NSScreen) -> NSImage? {
        let setting = (appConfig.peekBackground ?? "windows").trimmingCharacters(in: .whitespaces)
        let path: String
        switch setting.lowercased() {
        case "windows", "": return nil
        case "wallpaper":
            guard let url = NSWorkspace.shared.desktopImageURL(for: screen) else { return nil }
            path = url.path
        default:
            path = (setting as NSString).expandingTildeInPath
        }
        if let cached = peekPictureCache[path] { return cached }
        let image = NSImage(contentsOfFile: path)
        if let image { peekPictureCache[path] = image }
        return image
    }

    func schedulePeekEnd() {
        peekTimer?.invalidate()
        peekTimer = Timer.scheduledTimer(withTimeInterval: max(0.5, peekSeconds), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.endPeek() }
        }
    }

    func endPeek() {
        guard peekActive else { return }
        peekActive = false
        statusItem.button?.image = menuBarIcon(filled: false)
        peekTimer?.invalidate()
        peekTimer = nil
        hideVeils()
        gklets.forEach { $0.endPeek() }
    }

    /// The background behind the Gklets while peeking and in edit mode (see peekBackground).
    func showVeils(onClick: @escaping () -> Void) {
        hideVeils()
        let tint = parseColor(appConfig.peekColor, fallback: NSColor.black.withAlphaComponent(0.2))
        let usesPicture = (appConfig.peekBackground ?? "windows").lowercased() != "windows"
        veils = (peekVeil > 0 || usesPicture) ? NSScreen.screens.map { screen in
            PeekVeil(screen: screen, tint: tint, picture: peekPicture(for: screen), onClick: onClick)
        } : []
        // a picture covers the windows completely; frosted glass uses peekVeil as its strength
        let veilAlpha = usesPicture ? 1 : CGFloat(peekVeil)
        for v in veils {
            v.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.3
                v.animator().alphaValue = veilAlpha
            }
        }
    }

    func hideVeils() {
        let old = veils
        veils = []
        for v in old {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                v.animator().alphaValue = 0
            }, completionHandler: { v.orderOut(nil) })
        }
    }

    /// Tap: show for peekSeconds. Hold: show while held. Tap again while shown: hide.
    func hotKeyPressed() {
        if peekActive && peekTimer != nil {
            hotKeyEndsPeek = true
            endPeek()
            return
        }
        hotKeyEndsPeek = false
        hotKeyDownAt = Date()
        startPeek(hold: true)
    }

    func hotKeyReleased() {
        if hotKeyEndsPeek { hotKeyEndsPeek = false; return }
        guard peekActive else { return }
        let held = Date().timeIntervalSince(hotKeyDownAt ?? Date())
        if held > 0.45 { endPeek() } else { schedulePeekEnd() }
    }

    /// Tooltip of the menu bar icon, with the peek shortcut if one is set.
    func updateToolTip() {
        statusItem?.button?.toolTip = hotKeySpec.map {
            String(format: L("Click or %@: show all Gklets · Right-click: menu"), $0.display)
        } ?? L("Click: show all Gklets · Right-click: menu")
    }

    /// (Re-)registers the global shortcut when the config value changes.
    func updateHotKey() {
        defer { updateToolTip() }
        let text = appConfig.peekHotkey ?? "ctrl+opt+cmd+space"
        guard text != registeredHotKey else { return }
        registeredHotKey = text
        hotKey = nil
        hotKeySpec = nil
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        guard let spec = HotKeySpec(text) else {
            alert(L("Keyboard shortcut"), String(format: L("“%@” is not a valid keyboard shortcut.\nExample: \"ctrl+opt+cmd+space\""), text))
            return
        }
        guard let hk = HotKey(spec) else {
            alert(L("Keyboard shortcut"), String(format: L("%@ is already used by another app.\nChoose a different one under \"peekHotkey\" in config.json."), spec.display))
            return
        }
        hk.onPress = { [weak self] in MainActor.assumeIsolated { self?.hotKeyPressed() } }
        hk.onRelease = { [weak self] in MainActor.assumeIsolated { self?.hotKeyReleased() } }
        hotKey = hk
        hotKeySpec = spec
    }

    @objc func quit() { NSApp.terminate(nil) }

    func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.alertStyle = .warning
        keepInFront(a.window)
        a.runModal()
    }
}

// MARK: - Start

let app = NSApplication.shared
let controller = MainActor.assumeIsolated { AppController() }
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
