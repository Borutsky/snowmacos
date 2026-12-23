// Snow for macOS: falling snow that piles up on your windows.
// A homage to "Snow 1.0" by Marcin Smereka.
import AppKit
import QuartzCore

let columnWidth: CGFloat = 4
let maxWindowPile: CGFloat = 22
let maxGroundPile: CGFloat = 32

// MARK: - Settings

enum Settings {
    static let amounts: [(name: String, flakes: Int)] =
        [("Light", 120), ("Medium", 260), ("Heavy", 550), ("Blizzard", 1000)]

    static func register() {
        UserDefaults.standard.register(defaults: ["flakes": 260, "wind": true, "pile": true])
    }
    static var flakes: Int {
        get { UserDefaults.standard.integer(forKey: "flakes") }
        set { UserDefaults.standard.set(newValue, forKey: "flakes") }
    }
    static var wind: Bool {
        get { UserDefaults.standard.bool(forKey: "wind") }
        set { UserDefaults.standard.set(newValue, forKey: "wind") }
    }
    static var pile: Bool {
        get { UserDefaults.standard.bool(forKey: "pile") }
        set { UserDefaults.standard.set(newValue, forKey: "pile") }
    }
}

// MARK: - Artwork

/// Flakes get a faint blue rim so they stay visible over white windows.
func flakeImage(crystal: Bool) -> CGImage {
    let s = 48
    let ctx = CGContext(data: nil, width: s, height: s, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let rim = CGColor(srgbRed: 0.35, green: 0.5, blue: 0.75, alpha: 0.7)
    ctx.setShadow(offset: .zero, blur: 5, color: rim)
    ctx.translateBy(x: CGFloat(s) / 2, y: CGFloat(s) / 2)
    if crystal {
        ctx.setStrokeColor(.white)
        ctx.setLineWidth(3.5)
        ctx.setLineCap(.round)
        for _ in 0..<6 {
            ctx.move(to: .zero); ctx.addLine(to: CGPoint(x: 0, y: 19))
            ctx.move(to: CGPoint(x: 0, y: 11)); ctx.addLine(to: CGPoint(x: 5, y: 16))
            ctx.move(to: CGPoint(x: 0, y: 11)); ctx.addLine(to: CGPoint(x: -5, y: 16))
            ctx.rotate(by: .pi / 3)
        }
        ctx.strokePath()
    } else {
        ctx.setFillColor(.white)
        ctx.fillEllipse(in: CGRect(x: -16, y: -16, width: 32, height: 32))
    }
    return ctx.makeImage()!
}

// MARK: - Snow piles

/// A height map of settled snow along a horizontal edge.
final class Pile {
    var frame: CGRect            // y grows downwards; snow sits on frame.minY
    var heights: [CGFloat]
    var visible: [Bool]
    let maxHeight: CGFloat
    private let seed = CGFloat.random(in: 0...100)
    let layer = CAShapeLayer()
    var dirty = true
    var onScreen = true

    init(frame: CGRect, maxHeight: CGFloat) {
        self.frame = frame
        self.maxHeight = maxHeight
        let n = Pile.columns(frame.width)
        heights = Array(repeating: 0, count: n)
        visible = Array(repeating: true, count: n)
        layer.fillColor = CGColor(srgbRed: 0.98, green: 0.99, blue: 1, alpha: 1)
        layer.strokeColor = CGColor(srgbRed: 0.6, green: 0.7, blue: 0.86, alpha: 0.8)
        layer.lineWidth = 0.75
    }

    static func columns(_ width: CGFloat) -> Int { max(1, Int(width / columnWidth)) }

    func column(at x: CGFloat) -> Int? {
        let i = Int(((x - frame.minX) / columnWidth).rounded(.down))
        return heights.indices.contains(i) ? i : nil
    }

    func resize(to width: CGFloat) {
        let n = Pile.columns(width)
        guard n != heights.count else { return }
        if n < heights.count {
            heights.removeLast(heights.count - n)
        } else {
            heights += Array(repeating: 0, count: n - heights.count)
        }
        visible = Array(repeating: true, count: n)
        dirty = true
    }

    func deposit(at i: Int, amount: CGFloat) {
        for (offset, share) in [(-2, 0.25), (-1, 0.7), (0, 1.0), (1, 0.7), (2, 0.25)] {
            let j = i + offset
            guard heights.indices.contains(j) else { continue }
            // Taper towards the edges so drifts look rounded.
            let edge = CGFloat(min(j, heights.count - 1 - j)) + 1
            // Uneven limits and slowing growth keep a full pile from turning into a flat slab.
            let c = CGFloat(j)
            let drift = 0.72 + 0.16 * sin(c * 0.071 + seed) + 0.12 * sin(c * 0.193 + seed * 2.3)
            let limit = min(maxHeight * drift, 2 + edge * 1.4)
            heights[j] += amount * share * max(0, 1 - heights[j] / limit)
        }
        // Snow slides off steep slopes.
        for j in max(1, i - 6)..<max(1, min(heights.count, i + 7)) {
            let diff = heights[j] - heights[j - 1]
            if abs(diff) > 3 {
                heights[j] -= diff * 0.25
                heights[j - 1] += diff * 0.25
            }
        }
        dirty = true
    }

    func redraw() {
        guard dirty else { return }
        dirty = false
        let path = CGMutablePath()
        var i = 0
        while i < heights.count {
            guard visible[i], heights[i] > 0.3 else { i += 1; continue }
            let start = i
            while i < heights.count, visible[i], heights[i] > 0.3 { i += 1 }
            // One smooth mound for each uninterrupted run of snow.
            func x(_ c: Int) -> CGFloat { (CGFloat(c) + 0.5) * columnWidth }
            path.move(to: CGPoint(x: CGFloat(start) * columnWidth, y: 0))
            var previous = CGPoint(x: x(start), y: -heights[start])
            path.addLine(to: previous)
            for c in (start + 1)..<max(start + 1, i) {
                let p = CGPoint(x: x(c), y: -heights[c])
                path.addQuadCurve(to: CGPoint(x: (previous.x + p.x) / 2, y: (previous.y + p.y) / 2),
                                  control: previous)
                previous = p
            }
            path.addLine(to: previous)
            path.addLine(to: CGPoint(x: CGFloat(i) * columnWidth, y: 0))
            path.closeSubpath()
        }
        layer.path = path
    }
}

// MARK: - Window tracking

struct WindowInfo { let id: CGWindowID; let frame: CGRect }

/// Ordinary windows, front to back, in global top-left coordinates.
/// Reads only positions, so no Screen Recording permission is needed.
func visibleWindows() -> [WindowInfo] {
    let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
    guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
    let me = Int(getpid())
    return list.compactMap { w in
        guard w[kCGWindowLayer as String] as? Int == 0,
              w[kCGWindowOwnerPID as String] as? Int != me,
              (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1,
              let id = w[kCGWindowNumber as String] as? Int,
              let dict = w[kCGWindowBounds as String] as? NSDictionary,
              let r = CGRect(dictionaryRepresentation: dict),
              r.width >= 80, r.height >= 50 else { return nil }
        return WindowInfo(id: CGWindowID(id), frame: r)
    }
}

func windowExists(_ id: CGWindowID) -> Bool {
    let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
    return !(list ?? []).isEmpty
}

// MARK: - Simulation

struct Flake {
    var x, y, size, speed, phase, sway, spin: CGFloat
    var loose = false                // shaken off a window; not replaced when it lands
    var ignores: CGWindowID = 0      // the window it was shaken off
    let layer: CALayer
}

final class Scene {
    let size: CGSize
    let origin: CGPoint              // screen's top-left in global coordinates
    let menuBarHeight: CGFloat
    let root = CALayer()
    private let pileLayer = CALayer()
    private let flakeLayer = CALayer()
    private let images = [flakeImage(crystal: false), flakeImage(crystal: true)]
    private let scale: CGFloat
    private var flakes: [Flake] = []
    private(set) var piles: [CGWindowID: Pile] = [:]
    private let ground: Pile
    private var time: CGFloat = 0
    private var nextPoll: CGFloat = 0
    private var nextCleanup: CGFloat = 0
    private var lastMovement: CGFloat = -10

    init(size: CGSize, origin: CGPoint, menuBarHeight: CGFloat, scale: CGFloat) {
        self.size = size
        self.origin = origin
        self.menuBarHeight = menuBarHeight
        self.scale = scale
        root.isGeometryFlipped = true
        root.frame = CGRect(origin: .zero, size: size)
        root.masksToBounds = true
        root.addSublayer(pileLayer)
        root.addSublayer(flakeLayer)
        ground = Pile(frame: CGRect(x: 0, y: size.height, width: size.width + columnWidth, height: 1),
                      maxHeight: maxGroundPile)
        add(ground)
    }

    private func add(_ pile: Pile) {
        pile.layer.contentsScale = scale
        pile.layer.position = pile.frame.origin
        pileLayer.addSublayer(pile.layer)
    }

    func clearSnow() {
        for pile in Array(piles.values) + [ground] {
            pile.heights = pile.heights.map { _ in 0 }
            pile.dirty = true
        }
    }

    // MARK: Flakes

    private func spawn(x: CGFloat, y: CGFloat, size: CGFloat, loose: Bool = false, ignores: CGWindowID = 0) {
        let layer = CALayer()
        layer.contents = images[size > 9 ? 1 : 0]
        layer.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        layer.opacity = Float(min(1, 0.55 + size / 20))
        layer.position = CGPoint(x: x, y: y)
        flakeLayer.addSublayer(layer)
        flakes.append(Flake(x: x, y: y, size: size,
                            speed: (loose ? 110 : 28) + size * 5 + .random(in: 0...20),
                            phase: .random(in: 0...(2 * .pi)), sway: .random(in: 6...22),
                            spin: .random(in: -1.2...1.2), loose: loose, ignores: ignores, layer: layer))
    }

    private func randomSize() -> CGFloat { 4 + 10 * pow(.random(in: 0...1), 2.2) }

    private func shake(_ pile: Pile, id: CGWindowID, fraction: CGFloat) {
        for i in pile.heights.indices where pile.heights[i] > 0.3 {
            let lost = pile.heights[i] * fraction
            pile.heights[i] -= lost
            if pile.visible[i], flakes.count < Settings.flakes + 500, .random(in: 0...1) < lost / 5 {
                spawn(x: pile.frame.minX + CGFloat(i) * columnWidth,
                      y: pile.frame.minY - .random(in: 0...max(1, lost)),
                      size: .random(in: 4...8), loose: true, ignores: id)
            }
        }
        pile.dirty = true
    }

    // MARK: Windows

    private func updateWindows() {
        let windows = Settings.pile
            ? visibleWindows().map { WindowInfo(id: $0.id, frame: $0.frame.offsetBy(dx: -origin.x, dy: -origin.y)) }
            : []
        var seen = Set<CGWindowID>()
        for (z, window) in windows.enumerated() {
            seen.insert(window.id)
            let frame = window.frame
            let pile: Pile
            if let existing = piles[window.id] {
                pile = existing
                let moved = hypot(frame.minX - pile.frame.minX, frame.minY - pile.frame.minY)
                if frame != pile.frame { lastMovement = time }
                // Moving a window shakes some of its snow loose.
                if moved > 2, pile.onScreen { shake(pile, id: window.id, fraction: min(0.5, moved / 500)) }
                pile.frame = frame
                pile.resize(to: frame.width)
            } else {
                pile = Pile(frame: frame, maxHeight: maxWindowPile)
                piles[window.id] = pile
                add(pile)
            }
            pile.onScreen = true
            pile.layer.isHidden = false
            pile.layer.position = frame.origin

            // Hide snow wherever a window in front covers this edge,
            // and keep it off the menu bar.
            let roomy = frame.minY > menuBarHeight + 6
            let front = windows[..<z].filter {
                $0.frame.minY < frame.minY && $0.frame.maxY > frame.minY - 1
            }
            for i in pile.visible.indices {
                let x = frame.minX + (CGFloat(i) + 0.5) * columnWidth
                let v = roomy && !front.contains { $0.frame.minX <= x && x <= $0.frame.maxX }
                if v != pile.visible[i] { pile.visible[i] = v; pile.dirty = true }
            }
        }

        // Windows on another Space or minimized keep their snow; closed ones drop it.
        let cleanup = time >= nextCleanup
        if cleanup { nextCleanup = time + 2 }
        for (id, pile) in piles where !seen.contains(id) {
            let justVanished = pile.onScreen
            pile.onScreen = false
            pile.layer.isHidden = true
            if (justVanished || cleanup), !windowExists(id) {
                if justVanished { shake(pile, id: id, fraction: 1) }
                pile.layer.removeFromSuperlayer()
                piles[id] = nil
            }
        }
    }

    private func land(_ f: Flake, from oldY: CGFloat) -> Bool {
        if Settings.pile {
            for (id, pile) in piles where pile.onScreen && id != f.ignores {
                guard oldY <= pile.frame.minY, f.y >= pile.frame.minY - maxWindowPile,
                      let i = pile.column(at: f.x), pile.visible[i],
                      f.y >= pile.frame.minY - pile.heights[i] else { continue }
                pile.deposit(at: i, amount: f.size * 0.16)
                return true
            }
            if let i = ground.column(at: f.x), f.y >= size.height - ground.heights[i] {
                ground.deposit(at: i, amount: f.size * 0.16)
                return true
            }
        }
        return f.y > size.height + 10
    }

    // MARK: Step

    func step(_ dt: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        time += dt

        if time >= nextPoll {
            updateWindows()
            // Track closely during a drag, otherwise poll lazily.
            nextPoll = time + (time - lastMovement < 1 ? 0 : 0.15)
        }

        let wind: CGFloat = Settings.wind
            ? 26 * sin(time * 0.11) + 16 * sin(time * 0.37 + 1) : 0

        var regular = 0
        var i = 0
        while i < flakes.count {
            var f = flakes[i]
            let oldY = f.y
            f.y += f.speed * dt
            f.phase += dt * 1.3
            f.x += (sin(f.phase) * f.sway + wind * (0.5 + f.size / 14)) * dt
            if f.x < -10 { f.x += size.width + 20 }
            if f.x > size.width + 10 { f.x -= size.width + 20 }

            let surplus = !f.loose && regular >= Settings.flakes
            if surplus || land(f, from: oldY) {
                f.layer.removeFromSuperlayer()
                flakes.swapAt(i, flakes.count - 1)
                flakes.removeLast()
                continue
            }
            if !f.loose { regular += 1 }
            f.layer.position = CGPoint(x: f.x, y: f.y)
            if f.size > 9 { f.layer.transform = CATransform3DMakeRotation(f.phase * f.spin, 0, 0, 1) }
            flakes[i] = f
            i += 1
        }

        // Top up gradually so the snowfall is even rather than arriving in a sheet.
        let missing = Settings.flakes - regular
        if missing > 0 {
            let expected = CGFloat(Settings.flakes) * dt / 10
            let count = min(missing, Int(expected + .random(in: 0..<1)))
            for _ in 0..<count { spawn(x: .random(in: 0...size.width), y: -12, size: randomSize()) }
        }

        ground.redraw()
        for pile in piles.values where pile.onScreen { pile.redraw() }
    }
}

// MARK: - Overlay

final class Overlay: NSObject {
    let scene: Scene
    private let panel: NSPanel
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    init(screen: NSScreen) {
        scene = makeScene(for: screen)
        panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        super.init()
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        // Without .fullScreenAuxiliary, full-screen apps stay snow-free.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        // AppKit resets isGeometryFlipped on a view's own layer, so the scene
        // must be a sublayer or the snow falls upwards.
        let host = CALayer()
        view.layer = host
        view.wantsLayer = true
        host.addSublayer(scene.root)
        panel.contentView = view
        panel.setFrame(screen.frame, display: true)
        panel.orderFrontRegardless()
        link = view.displayLink(target: self, selector: #selector(tick))
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : min(0.1, link.timestamp - last)
        last = link.timestamp
        scene.step(CGFloat(dt))
    }

    func close() {
        link?.invalidate()
        panel.close()
    }
}

func makeScene(for screen: NSScreen) -> Scene {
    let primaryHeight = NSScreen.screens[0].frame.height
    return Scene(size: screen.frame.size,
                 origin: CGPoint(x: screen.frame.minX, y: primaryHeight - screen.frame.maxY),
                 menuBarHeight: screen.frame.maxY - screen.visibleFrame.maxY,
                 scale: screen.backingScaleFactor)
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var overlays: [Overlay] = []
    private var item: NSStatusItem!
    private var snowing = true

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "Snow")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        NotificationCenter.default.addObserver(self, selector: #selector(rebuild),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        rebuild()
    }

    @objc private func rebuild() {
        overlays.forEach { $0.close() }
        overlays = snowing ? NSScreen.screens.map(Overlay.init) : []
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, on: Bool = false, tag: Int = 0) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
            i.tag = tag
            menu.addItem(i)
        }
        add("Let It Snow", #selector(toggleSnow), on: snowing)
        menu.addItem(.separator())
        for a in Settings.amounts {
            add(a.name, #selector(setAmount), on: a.flakes == Settings.flakes, tag: a.flakes)
        }
        menu.addItem(.separator())
        add("Wind", #selector(toggleWind), on: Settings.wind)
        add("Pile Up on Windows", #selector(togglePile), on: Settings.pile)
        add("Clear Snow", #selector(clear))
        menu.addItem(.separator())
        add("Quit Snow", #selector(quit))
    }

    @objc private func toggleSnow() { snowing.toggle(); rebuild() }
    @objc private func setAmount(_ sender: NSMenuItem) { Settings.flakes = sender.tag }
    @objc private func toggleWind() { Settings.wind.toggle() }
    @objc private func togglePile() { Settings.pile.toggle(); clear() }
    @objc private func clear() { overlays.forEach { $0.scene.clearSnow() } }
    @objc private func quit() { NSApp.terminate(nil) }
}

/// `Snow --snapshot out.png [seconds]` simulates offscreen and saves a picture of
/// only the snow plus window outlines; no screen contents are captured.
func snapshot(to path: String, seconds: Double) {
    let scene = makeScene(for: NSScreen.screens[0])
    for _ in 0..<Int(seconds * 30) { autoreleasepool { scene.step(1.0 / 30) } }
    let ctx = CGContext(data: nil, width: Int(scene.size.width), height: Int(scene.size.height),
                        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(srgbRed: 0.12, green: 0.2, blue: 0.35, alpha: 1))
    ctx.fill(CGRect(origin: .zero, size: scene.size))
    for w in visibleWindows().reversed() {
        let r = w.frame.offsetBy(dx: -scene.origin.x, dy: -scene.origin.y)
        let flipped = CGRect(x: r.minX, y: scene.size.height - r.maxY, width: r.width, height: r.height)
        ctx.setFillColor(CGColor(gray: 0.8, alpha: 1)); ctx.fill(flipped)
        ctx.setStrokeColor(CGColor(gray: 0.3, alpha: 1)); ctx.stroke(flipped)
    }
    // render(in:) ignores the root's own geometry flip, so apply it here.
    ctx.translateBy(x: 0, y: scene.size.height)
    ctx.scaleBy(x: 1, y: -1)
    scene.root.render(in: ctx)
    let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    do { try png.write(to: URL(fileURLWithPath: path)) } catch { print(error); exit(1) }
    print("windows tracked: \(scene.piles.count)")
}

Settings.register()
let app = NSApplication.shared
let args = CommandLine.arguments
if args.count >= 3, args[1] == "--snapshot" {
    snapshot(to: args[2], seconds: args.count > 3 ? Double(args[3]) ?? 60 : 60)
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
