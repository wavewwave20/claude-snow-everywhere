import AppKit
import QuartzCore

final class SnowPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

final class SnowView: NSView {
  let sky: Sky
  let front: Foreground
  let panel: SnowPanel
  let world: Snow
  let desktop: CGRect
  private var skyTime = 0.0

  init(screen: NSScreen, snow: Snow) {
    world = snow
    let frame = screen.frame
    desktop = frame
    let size = frame.size
    sky = Sky(size)
    front = Foreground(frame: frame, scale: screen.backingScaleFactor)
    panel = SnowPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    super.init(frame: CGRect(origin: .zero, size: size))
    wantsLayer = true
    layer?.addSublayer(sky.root)
    layer?.addSublayer(front.root)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.isMovable = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.ignoresMouseEvents = true
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
    panel.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary, .canJoinAllApplications,
    ]
    panel.contentView = self
    panel.setFrame(frame, display: true)
    panel.orderFrontRegardless()
  }

  required init?(coder: NSCoder) { fatalError() }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    world.down(panel.convertPoint(toScreen: event.locationInWindow))
  }

  override func mouseUp(with event: NSEvent) {
    world.up(at: panel.convertPoint(toScreen: event.locationInWindow))
  }

  func refresh(_ dt: Double, mouse: CGPoint, grab: Bool) {
    let onScreen = desktop.contains(mouse)
    let ignore = !(grab && onScreen && mouse.y > desktop.minY + 2)
    if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    skyTime += dt
    if skyTime >= 1.0 / 42 {
      sky.animate(
        skyTime, point: CGPoint(x: mouse.x - desktop.minX, y: mouse.y - desktop.minY),
        origin: desktop.origin, banks: world.banks)
      skyTime = 0
    }
    front.update(world)
  }

  func close() {
    panel.contentView = nil
    panel.close()
  }
}

final class SnowApp: NSObject, NSApplicationDelegate {
  private var status: NSStatusItem!
  private var views: [SnowView] = []
  private var timer: Timer?
  private var last = 0.0
  private var enabled = true
  private var interactive = true
  private let snow = Snow()
  private var link: NSObject?

  func applicationDidFinishLaunching(_ notification: Notification) {
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.button?.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: "claude snow everywhere")
    status.button?.toolTip = "claude snow everywhere · Move slowly across the snow to roll a snowball."
    menu()
    screens()
    NotificationCenter.default.addObserver(
      self, selector: #selector(screens),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  private func menu() {
    let m = NSMenu()
    func item(_ title: String, _ action: Selector?, _ key: String = "") -> NSMenuItem {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
      i.target = self
      m.addItem(i)
      return i
    }
    item(enabled ? "Turn Snow Off" : "Turn Snow On", #selector(toggle)).image =
      NSImage(systemSymbolName: "snowflake", accessibilityDescription: nil)
    if enabled {
      m.addItem(.separator())
      item("Enable Snowball Interactions", #selector(interact)).state = interactive ? .on : .off
      _ = item("Reset Snow", #selector(reset))
      if interactive {
        _ = item("Stack snowballs from largest to smallest.", nil)
        _ = item("Drag and flick to throw a snowball.", nil)
      }
    }
    m.addItem(.separator())
    _ = item("Quit claude snow everywhere", #selector(quit), "q")
    status.menu = m
  }

  @objc func screens() {
    snow.up()
    for v in views { v.close() }
    views = NSScreen.screens.map { screen in
      let v = SnowView(screen: screen, snow: snow)
      if !enabled { v.panel.orderOut(nil) }
      return v
    }
    snow.layout(NSScreen.screens.map(Surface.init))
    start()
  }

  private func start() {
    timer?.invalidate()
    if #available(macOS 14.0, *) { (link as? CADisplayLink)?.invalidate() }
    link = nil
    guard enabled else { return }
    last = CACurrentMediaTime()
    if #available(macOS 14.0, *),
      let screen = NSScreen.screens.max(by: {
        $0.maximumFramesPerSecond < $1.maximumFramesPerSecond
      })
    {
      let sync = screen.displayLink(target: self, selector: #selector(tick))
      sync.add(to: .main, forMode: .common)
      link = sync
    } else {
      let t = Timer(
        timeInterval: 1.0 / 60, target: self, selector: #selector(tick), userInfo: nil,
        repeats: true)
      timer = t
      RunLoop.main.add(t, forMode: .common)
    }
  }

  @objc func tick() {
    let now = CACurrentMediaTime()
    let dt = min(0.1, now - last)
    last = now
    let cursor = NSEvent.mouseLocation
    let down = NSEvent.pressedMouseButtons & 1 != 0
    if snow.held != nil && !down { snow.up(at: cursor) }
    let active = interactive && (!down || snow.held != nil)
    snow.step(dt, cursor, interactive: active)
    let grab = active && (snow.held != nil || snow.canGrab(cursor))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for v in views { v.refresh(dt, mouse: cursor, grab: grab) }
    CATransaction.commit()
  }

  @objc func interact() {
    interactive.toggle()
    snow.up()
    menu()
  }

  @objc func toggle() {
    enabled.toggle()
    snow.up()
    for v in views {
      if enabled { v.panel.orderFrontRegardless() } else { v.panel.orderOut(nil) }
    }
    start()
    menu()
  }

  @objc func reset() { snow.reset() }
  @objc func quit() { NSApp.terminate(nil) }
}

let application = NSApplication.shared
let delegate = SnowApp()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
