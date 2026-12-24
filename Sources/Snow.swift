import Foundation

func clamp(_ value: Double, _ minValue: Double, _ maxValue: Double) -> Double {
  min(maxValue, max(minValue, value))
}

final class Ball {
  var x, y, mass: Double
  var vx = 0.0, vy = 0.0, roll = 0.0
  var support: Bank?
  var hidden: Bool { support.map { !$0.surface.covers(x) } ?? false }
  var column: [Ball] = []
  var age = 0.0, gazeX = 0.0, gazeY = 0.0
  var r: Double { sqrt(mass / (1.6 * .pi)) }
  var top: Ball { column.last ?? self }
  init(_ x: Double, _ y: Double, _ mass: Double) {
    self.x = x
    self.y = y
    self.mass = mass
  }

  func shift(_ dx: Double, _ dy: Double) {
    x += dx
    y += dy
    for p in column {
      p.x += dx
      p.y += dy
    }
  }
}

struct Crumb {
  var x, y, vx, vy, r: Double
}

// All ledges, balls and pointer events share AppKit's global coordinate system.
final class Snow {
  private(set) var banks: [Bank] = []
  private var bottom = 0.0
  var bases: [Ball] = []
  var crumbs: [Crumb] = []
  private(set) var held: Ball?
  private var push: Ball?
  private var sweepBank: Bank?
  private var lastPoint: CGPoint?
  private var distance = 0.0, gathered = 0.0, speed = 0.0, recovery = 0.0
  private var hand = CGPoint.zero
  private var grabOffset = CGPoint.zero
  private var tugStart: CGPoint?
  private var tugTime = 0.0

  func layout(_ surfaces: [Surface]) {
    let old = Dictionary(uniqueKeysWithValues: banks.map { ($0.surface.id, $0) })
    bottom = surfaces.map(\.y).min() ?? 0
    banks = surfaces.map { s in
      guard let bank = old[s.id] else { return Bank(s) }
      if bank.surface != s {
        for b in bases where b.support === bank {
          b.shift(s.x - bank.x, s.y - bank.y)
          if b.x >= s.x + Double(s.width) || b.x < s.x { b.support = nil }
        }
        bank.reshape(s)
      }
      return bank
    }
    for b in bases {
      if let support = b.support, !banks.contains(where: { $0 === support }) { b.support = nil }
    }
    if let bank = sweepBank, !banks.contains(where: { $0 === bank }) { stopSweep() }
  }

  func reset() {
    up()
    bases.removeAll()
    crumbs.removeAll()
    banks = banks.map { Bank($0.surface) }
  }

  func bank(at p: CGPoint, margin: Double = 2) -> Bank? {
    banks.first { bank in
      let y = p.y - bank.y
      return y >= -margin && y < 61 + margin && bank.surface.covers(p.x)
        && bank.height(p.x) > max(0.4, y - margin)
    }
  }

  // The hand stays on a ledge while the rolling ball removes snow beneath it.
  private func ledge(_ p: CGPoint) -> Bank? {
    banks.first {
      p.y >= $0.y - 4 && p.y <= $0.y + max($0.surface.ceiling, $0.height(p.x)) + 4
        && $0.surface.covers(p.x)
    }
  }

  func near(_ p: CGPoint) -> (Ball, Ball)? {
    for b in bases.reversed() where !b.hidden {
      for part in b.column.reversed() {
        if hypot(part.x - p.x, part.y - p.y) <= part.r + 4 { return (b, part) }
      }
      if hypot(b.x - p.x, b.y - p.y) <= b.r + 4 { return (b, b) }
    }
    return nil
  }

  func canGrab(_ p: CGPoint) -> Bool { near(p) != nil || bank(at: p) != nil }

  private func stopSweep() {
    push = nil
    sweepBank = nil
    distance = 0
    gathered = 0
  }

  func down(_ p: CGPoint) {
    stopSweep()
    hand = p
    lastPoint = p
    grabOffset = .zero
    if let (base, part) = near(p) {
      if part === base || part !== base.top {
        held = base
        if !base.column.isEmpty { tugStart = p }
      } else {
        base.column.removeLast()
        base.age = 0
        bases.append(part)
        held = part
      }
      if let b = held {
        grabOffset = CGPoint(x: b.x - p.x, y: b.y - p.y)
        if tugStart == nil { b.support = nil }
        b.vx = 0
        b.vy = 0
      }
    } else if let bank = bank(at: p) {
      let b = Ball(p.x, p.y, 0.01)
      bases.append(b)
      held = b
      scoop(b, bank, amount: 2.5)
    }
  }

  func up(at point: CGPoint? = nil) {
    if let b = held, tugStart == nil {
      if let p = point {
        let x = p.x + grabOffset.x
        let y = p.y + grabOffset.y
        // Include the final few milliseconds of a short flick.
        b.vx += (x - hand.x - grabOffset.x) * 13
        b.vy += (y - hand.y - grabOffset.y) * 13
        b.x = x
        b.y = y
        if let base = bases.first(where: { base in
          base !== b && !base.hidden && base.support != nil
            && abs(x - base.top.x) < (base.top.r + b.r) * 0.72 && y >= base.top.y - 2
            && y <= base.top.y + base.top.r + b.r + 4
        }), abs(b.vx) < 400 {
          b.y = base.top.y + (base.top.r + b.r) * 0.88
          b.x = base.top.x
          b.vy = 0
          b.vx = 0
        } else if let bank = ledge(p) {
          b.y = max(b.y, bank.y + max(0, bank.height(b.x) * 0.34 - 1) + b.r)
          if abs(b.vy) < 160 { b.vy = 0 }
        }
      }
      if b.mass < 20 { burst(b) }
    }
    held = nil
    tugStart = nil
    tugTime = 0
    stopSweep()
    lastPoint = nil
  }

  private func scoop(_ b: Ball, _ bank: Bank, amount: Double) {
    for i in bank.indices(b.x, 22) {
      let u = (bank.x + Double(i) - b.x) / 22
      b.mass += 0.43 * bank.cut(i, to: bank.depth[i] - amount * max(0, 1 - u * u))
    }
  }

  private func spray(_ x: Double, _ y: Double, _ count: Int, _ speed: Double) {
    for _ in 0..<min(count, max(0, 360 - crumbs.count)) {
      crumbs.append(
        Crumb(
          x: x, y: y, vx: .random(in: -speed...speed),
          vy: .random(in: 12...max(13, speed * 1.25)), r: .random(in: 0.6...2.6)))
    }
  }

  private func burst(_ b: Ball) {
    for part in [b] + b.column { spray(part.x, part.y, Int(part.r * 3), 185) }
    b.mass = 0
    if held === b {
      held = nil
      tugStart = nil
      tugTime = 0
    }
    if push === b { push = nil }
  }

  private func collapse(_ b: Ball) {
    let h = b.column.reduce(b.r) { $0 + $1.r * 0.8 }
    b.support?.add(b.x, radius: max(12, b.r * 3.2), amount: h)
    burst(b)
  }

  // A slow horizontal sweep rolls a ball even with no mouse button pressed.
  private func sweep(_ p: CGPoint, _ dt: Double) {
    defer { lastPoint = p }
    guard held == nil, let old = lastPoint else { return }
    let dx = p.x - old.x
    let dy = p.y - old.y
    speed += (min(1500, hypot(dx, dy) / dt) - speed) * min(1, 20 * dt)
    if let b = push {
      if let s = sweepBank, s.surface.covers(b.x),
        abs(p.x - b.x) < b.r + 31 && p.y > s.y - 9 && p.y < b.y + b.r + 36
      {
        return
      }
      stopSweep()
    }
    guard hypot(dx, dy) < 120, let bank = ledge(p) else {
      stopSweep()
      return
    }
    if sweepBank !== bank {
      stopSweep()
      sweepBank = bank
    }
    if abs(dx) < 0.05 && abs(dy) < 0.05 { return }
    if let b = bases.first(where: {
      $0.support === bank && !$0.hidden && $0.column.isEmpty && ($0.x - old.x) * dx > 0
        && abs($0.x - old.x) < $0.r + 3 + abs(dx) && p.y <= $0.y + $0.r
    }), abs(dx) > abs(dy) {
      push = b
      distance = dx.sign == .plus ? 1 : -1
      return
    }
    guard near(p) == nil else { return }
    if distance * dx < 0 {
      distance = 0
      gathered = 0
    }
    let steps = max(1, Int(ceil(abs(dx) / 2)))
    for j in 1...steps {
      let x = old.x + dx * Double(j) / Double(steps)
      for i in bank.indices(x, 11) {
        let s = bank.x + Double(i) - x
        gathered += bank.cut(i, to: max(0.9, p.y - bank.y - 7) + s * s * 0.22) * 0.29
      }
    }
    if speed > 600 {
      if gathered > 10 { spray(p.x, p.y, min(16, Int(gathered / 10)), 120) }
      gathered = 0
      distance = 0
      return
    }
    if abs(dy) <= abs(dx) * 1.5 { distance += dx }
    if abs(distance) >= 44 || gathered >= 300 {
      let way = distance >= 0 ? 1.0 : -1.0
      let x = p.x + way * 10
      if (gathered > 3 || bank.height(x) > 1) && abs(dx) > 0 {
        let b = Ball(x, bank.y + 5, max(140, gathered + 55))
        b.vx = speed * way
        b.support = bank
        bases.append(b)
        push = b
      }
      distance = way
      gathered = 0
    }
  }

  private func roll(_ b: Ball, on bank: Bank, dx: Double) {
    guard bank.surface.covers(b.x), b.column.isEmpty, abs(b.vx) > 20,
      b.y <= bank.y + bank.height(b.x) + b.r + 2
    else { return }
    let before = b.mass
    let r = b.r
    for i in bank.indices(b.x, max(3, r)) {
      let s = bank.x + Double(i) - b.x
      let lower = b.y - bank.y - sqrt(max(0, r * r - s * s)) - 1
      b.mass += 0.43 * bank.cut(i, to: lower)
    }
    if b !== held { b.vx *= before / b.mass }
    if b === push { b.mass += abs(dx) * 2 }
    b.roll -= dx / max(6, r)
  }

  private func move(_ b: Ball, _ dt: Double) {
    if b.hidden || (b === held && tugStart != nil) { return }
    let oldX = b.x
    let oldY = b.y
    if b === held {
      let x = hand.x + grabOffset.x
      let y = hand.y + grabOffset.y
      let follow = 1 - exp(-dt * 55)
      b.x += (x - b.x) * follow
      b.y += (y - b.y) * follow
      let response = 1 - exp(-dt * 36)
      b.vx += ((b.x - oldX) / dt - b.vx) * response
      b.vy += ((b.y - oldY) / dt - b.vy) * response
      if let bank = ledge(hand), abs(hand.x - b.x) < b.r + 45 {
        if b.mass < 230 && bank.surface.covers(b.x) { scoop(b, bank, amount: 60 * dt) }
        b.y = max(b.y, bank.y + max(0, bank.height(b.x) * 0.34 - 1) + b.r)
        if b.y > y { b.vy = 0 }
        roll(b, on: bank, dx: b.x - oldX)
      }
      return
    }
    if b === push {
      let way = distance >= 0 ? 1.0 : -1.0
      let k = 1500 / (1 + b.mass / 1500)
      let gap = max(0, way * (hand.x - b.x) + b.r + 3)
      b.vx += (way * gap * k - 1.8 * sqrt(k) * b.vx) * dt
    } else {
      b.vx *= 1 - 0.5 * dt
    }
    b.vy -= 1500 * dt
    b.y += b.vy * dt
    b.x += b.vx * dt
    let previous = b.support
    b.support = nil
    let r = b.r
    if b.vy <= 0 {
      for bank in banks {
        let z = bank.y
        if b.y - r > z + 62 || (oldY - r < z - 1 && previous !== bank) { continue }
        let level = z + r + max(0, bank.height(b.x) * 0.34 - 1)
        guard b.y <= level || (previous === bank && b.y <= level + 3) else { continue }
        let fraction = clamp((oldY - level) / max(oldY - b.y, 0.001), 0, 1)
        let atX = oldX + (b.x - oldX) * fraction
        guard bank.surface.covers(b.x), bank.surface.covers(atX) || previous != nil else {
          continue
        }
        if b.vy < -390 && previous == nil {
          let impact = min(1, abs(b.vy) / 950)
          spray(b.x, level, Int(32 * impact), 155)
          bank.add(b.x, radius: r * 1.8, amount: impact * 4)
          b.vx *= 0.65
          b.vy *= -0.19
        } else {
          b.support = bank
          b.vy = 0
          b.vx -= clamp(b.vx, -110 * dt, 110 * dt)
          if !b.column.isEmpty { b.vx *= exp(-22 * dt) }
        }
        b.y = level
        roll(b, on: bank, dx: b.x - oldX)
        return
      }
    }
    b.roll -= (b.x - oldX) * 0.15 / max(6, r)
  }

  private func collide(_ a: Ball, _ b: Ball) {
    guard a.mass > 0, b.mass > 0, !a.hidden, !b.hidden else { return }
    let upper = a.y > b.y ? a : b
    let lower = a === upper ? b : a
    let t = lower.top
    let dx = upper.x - t.x
    let dy = upper.y - t.y
    let span = (upper.r + t.r) * 0.88
    if upper.column.isEmpty, abs(dx) < span * 0.8, dy > 0, dy <= span + 0.5,
      hypot(dx, dy) <= span + 0.5, lower.support != nil, upper.vy <= 0
    {
      if upper === held {
        upper.y = t.y + sqrt(max(0, span * span - dx * dx))
        upper.vy = 0
        return
      }
      lower.column.append(upper)
      lower.age = 0
      if push === upper { push = nil }
      upper.support = nil
      upper.vx = 0
      upper.vy = 0
      bases.removeAll { $0 === upper }
      if upper.r > t.r { collapse(lower) }
      return
    }
    let gap = (a.r + b.r) * 0.88 - abs(a.x - b.x)
    guard gap > 0, abs(a.y - b.y) < max(a.r, b.r), a.support != nil || b.support != nil else {
      return
    }
    if held !== a && held !== b && hypot(a.vx - b.vx, a.vy - b.vy) > 470 {
      burst(a)
      burst(b)
      return
    }
    let big = a.r > b.r ? a : b
    let small = big === a ? b : a
    if big.mass > small.mass * 3, big.column.isEmpty, small.column.isEmpty,
      (small.x - big.x) * big.vx > 0, abs(big.vx) > 90, small !== held
    {
      big.mass += small.mass
      small.mass = 0
      spray(small.x, small.y, 6, 48)
      return
    }
    let sign = a.x < b.x ? -1.0 : 1.0
    let ratio = !a.column.isEmpty ? 0 : (!b.column.isEmpty ? 1 : b.mass / (a.mass + b.mass))
    let dv = min(0, (a.vx - b.vx) * sign)
    a.x += sign * gap * ratio
    b.x -= sign * gap * (1 - ratio)
    a.vx -= sign * dv * ratio
    b.vx += sign * dv * (1 - ratio)
  }

  func step(_ seconds: Double, _ pointer: CGPoint, interactive: Bool = true) {
    let dt = clamp(seconds, 0.001, 0.05)
    hand = pointer
    if interactive {
      sweep(pointer, dt)
    } else {
      stopSweep()
      lastPoint = nil
    }
    if let from = tugStart, let b = held {
      if hypot(pointer.x - from.x, pointer.y - from.y) > 2 { tugTime += dt }
      if tugTime > 0.06 { collapse(b) }
    }
    let steps = Int(ceil(dt * 240))
    let h = dt / Double(steps)
    if !bases.isEmpty {
      for _ in 0..<steps {
        for b in bases where b.mass > 0 { move(b, h) }
        if bases.count > 1 {
          let list = bases
          for (i, a) in list.enumerated() {
            for b in list.dropFirst(i + 1) {
              if abs(a.x - b.x) > a.r + b.r + abs(a.top.x - a.x) + abs(b.top.x - b.x) + a.top.r
                + b.top.r
              {
                continue
              }
              guard bases.contains(where: { $0 === a }) else { break }
              if bases.contains(where: { $0 === b }) { collide(a, b) }
            }
          }
        }
        bases.removeAll { $0.mass <= 0 || ($0 !== held && $0.y < bottom - 80 - $0.r) }
        for b in bases where !b.column.isEmpty && !b.hidden {
          b.age += h
          var below = b
          let lean = sin(12 * b.age) * exp(-3 * b.age) * 0.085
          let settle = 0.81 + 0.07 * exp(-14 * b.age)
          for part in b.column {
            part.mass += max(0, below.mass * 0.45 - part.mass) * 7 * h
            let span = (part.r + below.r) * settle
            part.x = below.x + span * sin(lean)
            part.y = below.y + span * cos(lean)
            below = part
          }
          b.gazeX += (clamp((hand.x - b.top.x) / 60, -1, 1) - b.gazeX) * 9 * h
          b.gazeY += (clamp((hand.y - b.top.y) / 70, -1, 1) - b.gazeY) * 9 * h
        }
      }
    }
    for i in crumbs.indices {
      crumbs[i].vy -= 780 * dt
      crumbs[i].x += crumbs[i].vx * dt
      crumbs[i].y += crumbs[i].vy * dt
    }
    crumbs.removeAll {
      $0.y < bottom - 10 || ($0.vy < 0 && bank(at: CGPoint(x: $0.x, y: $0.y)) != nil)
    }
    recovery += seconds
    if recovery >= 0.32 {
      for bank in banks { bank.recover(recovery) }
      recovery = 0
    }
  }
}
