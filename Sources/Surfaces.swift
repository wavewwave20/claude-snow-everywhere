import AppKit

struct Surface: Equatable {
  let id: Int
  let x, y: Double
  let width: Int
  let ceiling = 23.0

  init(_ screen: NSScreen) {
    id = (screen.deviceDescription[.init("NSScreenNumber")] as! NSNumber).intValue
    x = screen.frame.minX
    y = screen.visibleFrame.minY + 3
    width = Int(screen.frame.width)
  }

  func covers(_ px: Double) -> Bool { px >= x && px < x + Double(width) }
}

final class Bank {
  var surface: Surface
  private(set) var depth: [Double]
  private var target: [Double]
  private var recovering = false
  static let tile = 256
  private(set) var revisions: [Int]
  var x: Double { surface.x }
  var y: Double { surface.y }
  var width: Int { surface.width }

  init(_ s: Surface) {
    surface = s
    target = Self.profile(s)
    depth = target
    revisions = Array(repeating: 1, count: (s.width + Self.tile - 1) / Self.tile)
  }

  private static func profile(_ s: Surface) -> [Double] {
    (0..<s.width).map { i in
      let x = Double(i)
      let h = 1 + 0.09 * sin(x / 73) + 0.06 * sin(x / 31) + 0.036 * cos(x / 13)
      return s.ceiling * h
    }
  }

  func reshape(_ s: Surface) {
    if s.width != width {
      let full = Self.profile(s)
      var next = full
      for i in 0..<min(width, s.width) {
        next[i] = full[i] * depth[i] / max(0.5, target[i])
      }
      target = full
      depth = next
      revisions = Array(
        repeating: (revisions.max() ?? 0) + 1, count: (s.width + Self.tile - 1) / Self.tile)
      recovering = true
    }
    surface = s
  }

  func height(_ px: Double) -> Double {
    let i = Int(floor(px - x))
    return depth.indices.contains(i) ? depth[i] : 0
  }

  func indices(_ px: Double, _ radius: Double) -> Range<Int> {
    let start = max(0, Int(floor(px - x - radius)))
    return start..<max(start, min(width, Int(ceil(px - x + radius)) + 1))
  }

  private func changed(_ i: Int) {
    let k = i / Self.tile
    revisions[k] &+= 1
    if i % Self.tile < 5 && k > 0 { revisions[k - 1] &+= 1 }
    if i % Self.tile >= Self.tile - 5 && k + 1 < revisions.count { revisions[k + 1] &+= 1 }
  }

  func cut(_ i: Int, to level: Double) -> Double {
    let d = depth[i] - max(0.5, level)
    guard d > 0 else { return 0 }
    depth[i] -= d
    recovering = true
    changed(i)
    return d
  }

  func add(_ px: Double, radius: Double, amount: Double) {
    for i in indices(px, radius) {
      let f = max(0, 1 - pow((x + Double(i) - px) / radius, 2))
      depth[i] = min(58, depth[i] + amount * f * f)
      changed(i)
    }
    recovering = true
  }

  func recover(_ dt: Double) {
    guard recovering else { return }
    let part = 1 - exp(-dt / 38)
    recovering = false
    for i in depth.indices where abs(target[i] - depth[i]) > 0.06 {
      let before = depth[i]
      depth[i] += (target[i] - before) * part
      if Int(before * 5) != Int(depth[i] * 5) { changed(i) }
      recovering = true
    }
  }
}
