import AppKit
import QuartzCore

private struct Gust {
  let x, y, dx, dy: Double
  var intensity = 1.0
}

private final class Flake {
  var x, y: Double
  var vx = 0.0, vy = 0.0
  let z = pow(Double.random(in: 0...1), 1.6)
  let phase = Double.random(in: 0...7)
  let layer = CALayer()

  init(_ size: CGSize) {
    x = .random(in: 0...size.width)
    y = .random(in: 0...size.height)
    let r = 0.92 + 0.63 * z
    layer.bounds = CGRect(x: 0, y: 0, width: 4 * r, height: 4 * r)
    layer.contents = bitmap(12, 12, 2) { c in
      for j in 0..<14 {
        let t = Double(j) * Double.pi / 7
        let f =
          3 * (1 + 0.26 * sin(2 * t + phase * 9) + 0.2 * sin(phase * 31) * sin(3 * t + phase * 17))
        let p = CGPoint(x: 6 + cos(t) * f, y: 6 + sin(t) * f)
        if j == 0 { c.move(to: p) } else { c.addLine(to: p) }
      }
      c.closePath()
      c.setFillColor(rgb(0xffffff))
      c.setStrokeColor(rgb(0x6f90ba, 0.58))
      c.setLineWidth(1.65)
      c.drawPath(using: .fillStroke)
    }
    layer.opacity = 0
  }
}

final class Sky {
  let root = CALayer()
  private let size: CGSize
  private var snow: [Flake] = []
  private var gusts: [Gust] = []
  private var last: CGPoint?
  private var time = 0.0, lastTime = 0.0

  init(_ size: CGSize) {
    self.size = size
    let count = min(4000, Int((size.width * size.height / 11000).rounded()))
    for _ in 0..<count {
      let f = Flake(size)
      snow.append(f)
      root.addSublayer(f.layer)
    }
  }

  func animate(_ dt: Double, point: CGPoint, origin: CGPoint, banks: [Bank]) {
    time += dt
    if let p = last {
      let dx = point.x - p.x
      let dy = point.y - p.y
      let distance = hypot(dx, dy)
      if distance >= 14 || time - lastTime > 0.25 {
        if distance >= 14 && time - lastTime <= 0.25 {
          let k =
            min(1.25, 0.45 + 0.6 * distance / (1000 * (time - lastTime) + 1))
            * min(1, 90 / distance)
          gusts.append(Gust(x: point.x, y: point.y, dx: dx * k, dy: dy * k))
        }
        last = point
        lastTime = time
      }
    } else {
      last = point
    }
    for i in gusts.indices { gusts[i].intensity *= exp(-dt / 1.05) }
    gusts.removeAll { $0.intensity < 0.03 }
    if gusts.count > 100 { gusts.removeFirst(gusts.count - 100) }

    let ledges = banks.filter {
      $0.y >= origin.y - 60 && $0.y < origin.y + size.height
        && $0.x + Double($0.width) > origin.x && $0.x < origin.x + size.width
    }
    for f in snow {
      let offset = sin(time * (0.3 + 0.04 * f.phase) + f.phase) * (7 + 12 * f.z)
      var x = f.x + offset
      var windX = 0.0
      var windY = 0.0
      for g in gusts {
        let a = x - g.x
        let b = f.y - g.y
        if abs(a) > 315 || abs(b) > 315 { continue }
        let drag = g.intensity * exp(-(a * a + b * b) / 22050)
        let spin = (g.dx * b - g.dy * a) / 11025
        windX += drag * (g.dx - spin * b)
        windY += drag * (g.dy + spin * a)
      }
      let k = 0.4 / hypot(1, hypot(windX, windY) / 340)
      let response = min(1, dt * (3.5 + f.z * 2.5))
      f.vx += (k * windX - f.vx) * response
      f.vy += (k * windY - f.vy) * response
      f.x += dt * f.vx
      if f.x < 0 { f.x += size.width }
      if f.x > size.width { f.x -= size.width }
      let old = f.y
      f.y = min(size.height + 20, f.y + dt * (f.vy - 15 - 20 * f.z))
      let worldX = x + origin.x
      let landed = ledges.contains { bank in
        let relative = old + origin.y - bank.y
        guard relative >= 0, relative < 65, bank.surface.covers(worldX) else { return false }
        let surface = bank.y + bank.height(worldX) - origin.y
        return old >= surface && f.y < surface
      }
      if f.y < -4 || landed {
        f.x = .random(in: 0...size.width)
        f.y = size.height + 4
        x = f.x
      }
      let fade = clamp(min(time / 1.5, (size.height - f.y) / 60), 0, 1)
      f.layer.opacity = Float((0.4 + 0.27 * f.z) * fade)
      f.layer.position = CGPoint(x: x, y: f.y)
      f.layer.setAffineTransform(CGAffineTransform(rotationAngle: time * (f.phase - 3.5) * 0.2))
    }
  }
}
