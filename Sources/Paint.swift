import AppKit
import QuartzCore

func bitmap(_ w: Double, _ h: Double, _ scale: Double, draw: (CGContext) -> Void) -> CGImage {
  let c = CGContext(
    data: nil, width: Int(ceil(w * scale)), height: Int(ceil(h * scale)),
    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  c.scaleBy(x: scale, y: scale)
  draw(c)
  return c.makeImage()!
}

func rgb(_ hex: Int, _ alpha: Double = 1) -> CGColor {
  CGColor(
    red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
    blue: Double(hex & 255) / 255, alpha: alpha)
}

private func dot(_ c: CGContext, _ x: Double, _ y: Double, _ r: Double) {
  c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

private let grain = bitmap(100, 100, 2) { c in
  for _ in 0..<13500 {
    c.setFillColor(Bool.random() ? rgb(0x617183, 0.09) : rgb(0xffffff, 0.22))
    dot(c, .random(in: 0...100), .random(in: 0...100), .random(in: 0.15...0.67))
  }
}

private func frost(_ c: CGContext, _ shape: CGPath, _ rect: CGRect) {
  c.saveGState()
  c.addPath(shape)
  c.clip()
  let colors = [rgb(0xd3dce6), rgb(0xe9eaeb), rgb(0xf5f6f6)] as CFArray
  let gradient = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.36, 1])!
  c.drawLinearGradient(
    gradient, start: rect.origin, end: CGPoint(x: rect.minX, y: rect.maxY),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  c.draw(grain, in: CGRect(x: 0, y: 0, width: 100, height: 100), byTiling: true)
  c.restoreGState()
  c.setStrokeColor(rgb(0x7489a2, 0.3))
  c.setLineWidth(0.65)
  c.addPath(shape)
  c.strokePath()
}

func drawBall(_ c: CGContext, _ b: Ball) {
  let path = CGMutablePath()
  let r = b.r
  for i in 0..<64 {
    let a = Double(i) * Double.pi / 32
    let t = a - b.roll
    let rad = r * (1 + 0.025 * sin(3 * t) + 0.018 * sin(5 * t + 1))
    let p = CGPoint(x: b.x + rad * cos(a), y: b.y + rad * sin(a))
    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
  }
  path.closeSubpath()
  frost(c, path, CGRect(x: b.x - r, y: b.y - r, width: 2 * r, height: 2 * r))
}

private func features(_ c: CGContext, _ base: Ball) {
  let body = base.column.dropLast().last ?? base
  let head = base.top
  let t = base.age - 0.25
  let pop = 1 - exp(-7 * t) * cos(t * 14)
  let coal = rgb(0x3d3d3a)
  let orange = rgb(0xd97757)
  let r = head.r
  let face = min(r, 6 + 0.45 * r) * pop
  let x = head.x + (base.gazeX * 0.79 + 0.12) * r * 0.25
  let y = head.y + base.gazeY * 0.09 * r
  c.setLineCap(.round)
  c.setLineJoin(.round)
  if base.column.count >= 2 {
    c.saveGState()
    c.setAlpha(clamp((t - 0.05) * 6, 0, 1))
    c.setStrokeColor(rgb(0xc66146))
    c.setLineWidth(r * 0.52)
    c.move(to: CGPoint(x: head.x + 0.39 * r, y: head.y - r))
    c.addLine(to: CGPoint(x: head.x + 0.65 * r, y: head.y - 1.95 * r))
    c.strokePath()
    c.setStrokeColor(orange)
    c.setLineWidth(r * 0.46)
    c.move(to: CGPoint(x: head.x - r * 0.72, y: head.y - r * 0.77))
    c.addQuadCurve(
      to: CGPoint(x: head.x + r * 0.72, y: head.y - r * 0.77),
      control: CGPoint(x: head.x, y: head.y - r * 1.09))
    c.strokePath()
    c.restoreGState()
  }
  for side in [-1.0, 1.0] {
    c.setFillColor(coal)
    dot(c, x + side * r * 0.32, y + r * 0.34, face * 0.126)
    let wave = sin(min(1, t / 1.9) * Double.pi) * (0.3 + 0.27 * sin(15 * t))
    let theta = 0.52 + (side > 0 ? wave : 0)
    let len = (4.05 + 0.37 * body.r) * pop
    func branch(_ f: Double, _ extra: Double = 0) -> CGPoint {
      let a = theta + 0.13 * (f - 0.8) + 0.04 * sin(f * 9 + side) + extra
      return CGPoint(
        x: body.x + side * (body.r * 0.85 + cos(a) * len * f),
        y: body.y + body.r * 0.24 + sin(a) * len * f)
    }
    c.setStrokeColor(coal)
    c.setLineWidth(1.75)
    c.move(to: branch(0))
    for n in 1...10 { c.addLine(to: branch(Double(n) / 10)) }
    c.move(to: branch(0.61))
    c.addLine(to: branch(0.92, 0.32))
    c.strokePath()
  }
  c.setFillColor(orange)
  let nose = (0.12 + 0.79 * base.gazeX)
  c.move(to: CGPoint(x: x, y: y - face * 0.13))
  c.addQuadCurve(
    to: CGPoint(x: x, y: y + face * 0.16),
    control: CGPoint(x: x - face * 0.26 * (nose < 0 ? -1 : 1), y: y))
  let dx = face * (nose < 0 ? min(-0.15, nose) : max(0.15, nose))
  let dy = face * (0.07 + base.gazeY * 0.13)
  c.addLine(to: CGPoint(x: x + dx, y: y + dy + face * 0.06))
  c.addLine(to: CGPoint(x: x + dx, y: y + dy - face * 0.06))
  c.fillPath()
}

// Each tile uses the same texture. Digging only changes its local outline.
private let snowTexture = bitmap(Double(Bank.tile), 70, 2) { c in
  let shade = CGGradient(
    colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [rgb(0xd3dce6), rgb(0xe9eaeb), rgb(0xf5f6f6)] as CFArray, locations: [0, 0.36, 1])!
  c.drawLinearGradient(
    shade, start: .zero, end: CGPoint(x: 0, y: 31), options: [.drawsAfterEndLocation])
  c.draw(grain, in: CGRect(x: 0, y: 0, width: 100, height: 100), byTiling: true)
}

private let roundSnow = bitmap(160, 160, 2) { c in
  drawBall(c, Ball(80, 80, 72 * 72 * 1.6 * Double.pi))
}

private final class SnowTile {
  let layer = CALayer()
  private let outline = CAShapeLayer()
  private var revision = -1
  private var previous: Surface?
  private weak var bank: Bank?

  init(scale: Double) {
    layer.bounds = CGRect(x: 0, y: 0, width: Bank.tile, height: 70)
    layer.anchorPoint = .zero
    layer.contents = snowTexture
    outline.contentsScale = scale
    outline.frame = layer.bounds
    layer.mask = outline
  }

  func update(_ bank: Bank, _ index: Int) {
    let s = bank.surface
    let begin = index * Bank.tile
    let start = Double(begin) + s.x
    layer.position = CGPoint(x: start, y: s.y - 7)
    guard self.bank !== bank || revision != bank.revisions[index] || previous != s else { return }
    self.bank = bank
    revision = bank.revisions[index]
    previous = s
    let path = CGMutablePath()
    let right = min(Bank.tile, s.width - begin)
    func top(_ i: Int) -> Double {
      let j = begin + i
      let x = Double(j)
      var h = 0.0
      for n in -4...4 {
        let k = max(0, min(s.width - 1, j + n))
        h += Double(5 - abs(n)) * bank.depth[k] / 25
      }
      return 7 + h + min(1, h / 12) * (0.48 * sin(x / 8.1) + 0.17 * sin(x / 2.7))
    }
    path.move(to: CGPoint(x: 0, y: top(0)))
    for i in stride(from: 2, to: right, by: 2) {
      path.addLine(to: CGPoint(x: Double(i), y: top(i)))
    }
    path.addLine(to: CGPoint(x: Double(right), y: top(right)))
    path.addLine(to: CGPoint(x: right, y: 4))
    path.addLine(to: CGPoint(x: 0, y: 4))
    path.closeSubpath()
    outline.path = path
  }
}

final class Foreground {
  let root = CALayer()
  private let drifts = CALayer()
  private let bodies = CALayer()
  private let faces = CALayer()
  private var tiles: [SnowTile] = []
  private var balls: [CALayer] = []
  private var heads: [CALayer] = []
  private var stamps: [[Int]] = []
  private var bits: [CALayer] = []
  private let scale: Double
  private let frame: CGRect

  init(frame: CGRect, scale: Double) {
    self.scale = scale
    self.frame = frame
    root.position = CGPoint(x: -frame.minX, y: -frame.minY)
    root.addSublayer(drifts)
    root.addSublayer(bodies)
    root.addSublayer(faces)
  }

  private func visible(_ b: Ball, _ padding: Double) -> Bool {
    b.x + padding >= frame.minX && b.x - padding <= frame.maxX && b.y + padding >= frame.minY
      && b.y - padding <= frame.maxY
  }

  func update(_ snow: Snow) {
    var n = 0
    for bank in snow.banks
    where bank.y <= frame.maxY && bank.y + 62 >= frame.minY {
      for i in bank.revisions.indices {
        let start = bank.x + Double(i * Bank.tile)
        guard start < frame.maxX && start + Double(Bank.tile) > frame.minX else { continue }
        if n == tiles.count {
          let t = SnowTile(scale: scale)
          tiles.append(t)
          drifts.addSublayer(t.layer)
        }
        tiles[n].update(bank, i)
        n += 1
      }
    }
    while tiles.count > n { tiles.removeLast().layer.removeFromSuperlayer() }

    var count = 0
    var h = 0
    for b in snow.bases where !b.hidden {
      for index in -1..<b.column.count {
        let part = index < 0 ? b : b.column[index]
        guard visible(part, part.r * 1.1) else { continue }
        if count == balls.count {
          let l = CALayer()
          l.contents = roundSnow
          bodies.addSublayer(l)
          balls.append(l)
        }
        let l = balls[count]
        let side = max(1, part.r * 160 / 72)
        l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        l.position = CGPoint(x: part.x, y: part.y)
        l.setAffineTransform(CGAffineTransform(rotationAngle: part.roll))
        count += 1
      }
      guard !b.column.isEmpty, b.age > 0.25 else { continue }
      let body = b.column.dropLast().last ?? b
      let head = b.top
      let extent = ceil(max(head.r, body.r) * 2.5 + 10)
      guard visible(body, extent * 2) else { continue }
      if h == heads.count {
        let l = CALayer()
        faces.addSublayer(l)
        heads.append(l)
        stamps.append([])
      }
      let l = heads[h]
      let stamp = [
        body.r, head.r, head.x - body.x, head.y - body.y, b.gazeX, b.gazeY, min(2.2, b.age),
        Double(b.column.count),
      ].map { Int($0 * 40) }
      if stamps[h] != stamp {
        stamps[h] = stamp
        let width = extent * 2
        let height = ceil(extent + head.y - body.y + head.r + 5)
        l.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        l.anchorPoint = .zero
        l.contents = bitmap(width, height, min(scale, 1024 / max(width, height))) { c in
          c.translateBy(x: extent - body.x, y: extent - body.y)
          features(c, b)
        }
      }
      l.position = CGPoint(x: body.x - extent, y: body.y - extent)
      h += 1
    }
    while balls.count > count { balls.removeLast().removeFromSuperlayer() }
    while heads.count > h {
      heads.removeLast().removeFromSuperlayer()
      stamps.removeLast()
    }
    n = 0
    for p in snow.crumbs where frame.contains(CGPoint(x: p.x, y: p.y)) {
      if n == bits.count {
        let l = CALayer()
        l.backgroundColor = rgb(0xe9e9e8)
        root.addSublayer(l)
        bits.append(l)
      }
      bits[n].cornerRadius = p.r
      bits[n].frame = CGRect(x: p.x - p.r, y: p.y - p.r, width: 2 * p.r, height: 2 * p.r)
      n += 1
    }
    while bits.count > n { bits.removeLast().removeFromSuperlayer() }
  }
}
