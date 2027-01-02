// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation

/// The frame of the element that VoiceOver is on, in points.
struct Ring: Encodable, Equatable {
  let x, y, width, height: Double
}

struct Picture {
  private static let grey: UInt32 = 0xFF80_8080

  let width: Int
  private(set) var height: Int
  let scale: Int
  private let line, edge: UInt32
  private var pixels: [UInt32]
  private var isCut = false

  /// `isDark` is the setting of the system, not of the app: in dark mode the ring is white with a black edge.
  init?(_ image: CGImage, scale: Int, isDark: Bool) {
    let (width, height) = (image.width, image.height)
    var pixels = [UInt32](repeating: 0, count: width * height)
    let drawn = pixels.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return context != nil
    }
    guard drawn else { return nil }
    (self.width, self.height, self.scale, self.pixels) = (width, height, scale, pixels)
    (line, edge) = isDark ? (0xFFFF_FFFF, 0xFF00_0000) : (0xFF00_0000, 0xFFFF_FFFF)
  }

  /// The row where iOS's Caption Panel begins, when that came up after `before`. Its height depends on the letter size.
  func captionPanel(since before: Picture) -> Int? {
    guard width == before.width, height == before.height else { return nil }
    let isSame = { (x: Int, y: Int) in pixels[y * width + x] == before.pixels[y * width + x] }
    let isDark = { (x: Int, y: Int) in pixels[y * width + x] & 0x80_8080 == 0 }
    // The panel keeps its text out of these, and white text on a white app would look like no change.
    let margins = [0..<(width / 20), (width - width / 20)..<width].joined()
    let rows = (0..<height).reversed().prefix { y in
      margins.count(where: { !isSame($0, y) && isDark($0, y) }) * 2 > margins.count
    }.count
    let top = height - rows
    // Lower is the line of a ring, higher a sheet of the app.
    guard rows > 20 * scale, rows < min(100 * scale, height) else { return nil }
    // Right above it nothing changed, but both sides of a ring can be there, with their edges 12 pixels each.
    return (0..<width).count(where: { !isSame($0, top - 1) }) <= 24 ? top : nil
  }

  /// Without the rows from `row` on.
  func cut(at row: Int) -> Picture {
    guard row < height else { return self }
    var picture = self
    (picture.height, picture.isCut) = (row, true)
    picture.pixels.removeLast((height - row) * width)
    return picture
  }

  /// Whether the ring goes on below the cut.
  func isCut(_ ring: Ring) -> Bool { isCut && Box(ring, scale: scale).bottom == height }

  /// Every shape that looks like VoiceOver's ring. One that is not clear can also be a box in the color of the line.
  /// `isLine`: with sharp corners, as VoiceOver draws one around each line of a text on a web page that has several.
  func rings() -> [(ring: Ring, isClear: Bool, isLine: Bool)] {
    // The widths below were measured at 3 pixels per point.
    guard scale == 3 else { return [] }
    var rings: [(ring: Ring, isClear: Bool, isLine: Bool)] = []
    pixels.withUnsafeBufferPointer { pixels in
      var seen = [Bool](repeating: false, count: pixels.count)
      var queue: [Int] = []
      for start in pixels.indices where pixels[start] == line && !seen[start] {
        var shape = Box(x: start % width, y: start / width)
        var count = 0
        func visit(_ index: Int) {
          guard pixels[index] == line, !seen[index] else { return }
          seen[index] = true
          queue.append(index)
        }
        visit(start)
        while let index = queue.popLast() {
          let (x, y) = (index % width, index / width)
          count += 1
          shape.add(x: x, y: y)
          if x > 0 { visit(index - 1) }
          if x < width - 1 { visit(index + 1) }
          if y > 0 { visit(index - width) }
          if y < height - 1 { visit(index + width) }
        }
        if let ring = ring(shape, count: count) { rings.append(ring) }
      }
    }
    return rings
  }

  private func ring(_ shape: Box, count: Int) -> (ring: Ring, isClear: Bool, isLine: Bool)? {
    guard shape.right - shape.left >= 20, shape.bottom - shape.top >= 20 else { return nil }
    let corners = [shape.top, shape.bottom].flatMap { y in [shape.left, shape.right].map { y * width + $0 } }
    let isSharp = corners.allSatisfy { pixels[$0] == line }
    var (shape, sides) = (shape, sides(of: shape))
    // Where a frame ends between two pixels, the round corners alone can fill the next pixel.
    let isBulging = sides.map { !$0.cut && !$0.isUnbroken }
    if isBulging.contains(true) {
      if isBulging[0] { shape.left += 1 }
      if isBulging[1] { shape.top += 1 }
      if isBulging[2] { shape.right -= 1 }
      if isBulging[3] { shape.bottom -= 1 }
      sides = self.sides(of: shape)
    }
    let whole = sides.filter { !$0.cut }
    guard !whole.isEmpty, whole.allSatisfy(\.isUnbroken), !sides.contains(where: \.places.isEmpty),
      zip(sides, isBulging).allSatisfy({ !$1 || Self.isNear($0.middle.outside[0], line) })
    else { return nil }
    // iOS draws two kinds, see docs/src/content/docs/how-it-works.mdx: 6 pixels with an edge on both sides, or 5 with an edge outside only.
    let outside: [Int]
    var isClear = true
    var isLine = false
    if whole.allSatisfy({ $0.middle.outsideOfWide(line, edge) != nil }),
      // More pixels than a closed line has: a table, for instance.
      count <= 2 * 6 * (shape.right - shape.left + shape.bottom - shape.top + 2 - 2 * 6)
    {
      outside = sides.map { $0.middle.outsideOfWide(line, edge) ?? 0 }
      isLine = isSharp && !sides[0].cut && !sides[2].cut
    } else {
      // iOS draws a side at its true place, and a frame can end between two pixels. The border of an app can too, but it
      // has no other sides with exactly this grey. A black box can have a grey line at some sides, so there no melting.
      let greys = whole.compactMap { $0.greyOutside(edge) }
      let sharp = greys.count(where: { $0 == Self.grey })
      guard greys.count == whole.count, sharp == whole.count || sharp * 2 >= whole.count && isNarrow(whole, atMost: 6)
      else { return nil }
      outside = [5, 5, 2, 2]
      // Text can touch this line, and it melts into a border or an element of its own color.
      isClear =
        sharp == whole.count
        && (isNarrow(whole) || whole.count(where: { !$0.middle.hasOutside(Self.grey, edge, edge) }) >= 2)
    }
    let left = sides[0].cut ? 0 : shape.left + outside[0]
    let top = sides[1].cut ? 0 : shape.top + outside[1]
    let right = sides[2].cut ? self.width : shape.right + 1 - outside[2]
    let bottom = sides[3].cut ? self.height : shape.bottom + 1 - outside[3]
    let points = { (pixels: Int) in Double(pixels) / Double(scale) }
    let ring = Ring(x: points(left), y: points(top), width: points(right - left), height: points(bottom - top))
    return (ring, isClear, isLine)
  }

  private func sides(of shape: Box) -> [Side] {
    [
      side(shape.top...shape.bottom, cut: shape.left == 0) { (shape.left + $1, $0) },
      side(shape.left...shape.right, cut: shape.top == 0) { ($0, shape.top + $1) },
      side(shape.top...shape.bottom, cut: shape.right == width - 1) { (shape.right - $1, $0) },
      side(shape.left...shape.right, cut: shape.bottom == height - 1) { ($0, shape.bottom - $1) },
    ]
  }

  private func isNarrow(_ sides: [Side], atMost width: Int = 5) -> Bool {
    let places = sides.flatMap(\.straight)
    return places.count(where: { $0.width <= width }) * 2 >= places.count
  }

  private struct Side {
    let cut: Bool
    let isUnbroken: Bool
    let corners: Int
    let places: [Place]

    var middle: Place { places[places.count / 2] }
    /// Without the round corners.
    var straight: ArraySlice<Place> {
      let end = min(10, (places.count - 1) / 2)
      return places[end..<(places.count - end)]
    }

    /// The grey along a line of 5: another one where the frame ends between two pixels. `nil`: it is no such line.
    func greyOutside(_ edge: UInt32) -> UInt32? {
      guard let grey = middle.outside.first, grey & 0xFF_FFFF == (grey & 0xFF) * 0x01_0101 else { return nil }
      let isSharp = grey == Picture.grey
      // Another grey changes slightly on the way to a round corner.
      guard corners <= (isSharp ? 30 : 36),
        straight.allSatisfy({ place in
          place.width >= 5 && place.hasOutside(isSharp ? grey : place.outside[0], edge)
            && Picture.isNear(place.outside[0], grey)
        })
      else { return nil }
      return grey
    }
  }

  /// One place where a shape touches its box.
  private struct Place {
    /// Of the line, in pixels. Not counted further than 7.
    let width: Int
    /// The three pixels next to the line, the nearest first.
    let outside, inside: [UInt32]

    func hasOutside(_ colors: UInt32...) -> Bool { zip(outside, colors).allSatisfy(==) }

    /// How many pixels of a line of 6 lie outside of the frame. `nil`: it is no such line.
    func outsideOfWide(_ line: UInt32, _ edge: UInt32) -> Int? {
      // At the top of a circle the first pixel is not quite in the color of the line.
      let isLate = width == 5 && outside.first.map { Picture.isNear($0, line) } == true
      let outer = isLate ? outside.dropFirst() : outside[...]
      guard isLate || width == 6, inside.count == 3, inside[1] == edge, outer.dropLast().allSatisfy({ $0 == edge }),
        (outer + inside).allSatisfy({ Picture.isNear($0, edge) })
      else { return nil }
      return isLate ? 2 : 3
    }
  }

  private static func isNear(_ pixel: UInt32, _ color: UInt32) -> Bool {
    [0, 8, 16].allSatisfy { abs(Int(pixel >> $0 & 0xFF) - Int(color >> $0 & 0xFF)) <= 32 }
  }

  private func side(
    _ range: ClosedRange<Int>, cut: Bool, at position: (_ along: Int, _ inward: Int) -> (x: Int, y: Int)
  ) -> Side {
    func pixel(_ along: Int, _ inward: Int) -> UInt32? {
      let (x, y) = position(along, inward)
      return (0..<width).contains(x) && (0..<height).contains(y) ? pixels[y * width + x] : nil
    }
    // The second condition leaves out the background next to a round corner.
    let touching = range.filter { pixel($0, 0) == line && pixel($0, -1) != line }
    let places = touching.map { along in
      let width = (0..<7).prefix { pixel(along, $0) == line }.count
      return Place(
        width: width, outside: (1...3).compactMap { pixel(along, -$0) },
        inside: (0..<3).compactMap { pixel(along, width + $0) })
    }
    let isUnbroken = touching.first.map { ($0...touching.last!).allSatisfy { pixel($0, 0) == line } } ?? false
    return Side(cut: cut, isUnbroken: isUnbroken, corners: range.count - touching.count, places: places)
  }

  func equals(_ other: Picture, from row: Int) -> Bool {
    guard width == other.width, height == other.height else { return false }
    return pixels[(row * width)...] == other.pixels[(row * width)...]
  }

  /// Leaves out the lines of the given rings, and so many points outside of them.
  func equals(_ other: Picture, inside ring: Ring, without rings: [Ring], margin: Int = 4) -> Bool {
    guard width == other.width, height == other.height else { return false }
    let area = Box(ring, scale: scale)
    let lines = rings.map { Box($0, scale: scale) }
    for y in max(area.top, 0)..<min(area.bottom, height) {
      for x in max(area.left, 0)..<min(area.right, width) where pixels[y * width + x] != other.pixels[y * width + x] {
        if !lines.contains(where: { $0.isOnLine(x: x, y: y, scale: scale, margin: margin) }) { return false }
      }
    }
    return true
  }
}

private struct Box {
  var left, top, right, bottom: Int

  init(x: Int, y: Int) { (left, top, right, bottom) = (x, y, x, y) }

  init(_ ring: Ring, scale: Int) {
    let pixels = { (points: Double) in Int((points * Double(scale)).rounded()) }
    (left, top) = (pixels(ring.x), pixels(ring.y))
    (right, bottom) = (pixels(ring.x + ring.width), pixels(ring.y + ring.height))
  }

  mutating func add(x: Int, y: Int) {
    (left, top, right, bottom) = (min(left, x), min(top, y), max(right, x), max(bottom, y))
  }

  /// The corners can be anything from square to a circle.
  func isOnLine(x: Int, y: Int, scale: Int, margin: Int) -> Bool {
    let (outside, inside) = (margin * scale, 3 * scale)
    let (fromSide, fromTop) = (min(x - left, right - 1 - x), min(y - top, bottom - 1 - y))
    guard fromSide >= -outside, fromTop >= -outside else { return false }
    let radius = min(right - left, bottom - top) / 2
    if fromSide < inside || fromTop < inside { return true }
    guard fromSide < radius, fromTop < radius else { return false }
    return hypot(Double(radius - fromSide), Double(radius - fromTop)) > Double(radius - inside)
  }
}

/// What one screenshot shows about VoiceOver.
struct Sight {
  /// Without the Caption Panel, which marks every word that is spoken.
  let picture: Picture
  /// `nil` also when the panel hides its lower side.
  var ring: Ring? { visible.flatMap { picture.isCut($0) || !isWhole ? nil : $0 } }
  private let visible: Ring?
  /// What VoiceOver drew: one ring, or one around each line of a text. `visible` is the box around them all.
  private let drawn: [Ring]
  /// The same of the stops before this one. A page can keep its line around one of them for a while.
  private let passed: [Ring]
  /// False when the text can have more lines than can be seen.
  private let isWhole: Bool
  /// The one new shape, when it was left open whether that is VoiceOver's ring.
  private let doubted: Ring?
  /// Lines of the app that look like a ring, also earlier ones: VoiceOver's ring can hide them for a while.
  private let others: [Ring]
  private let isBeforeVoiceOver: Bool

  init(beforeVoiceOver picture: Picture) {
    (self.picture, visible, doubted, others, isBeforeVoiceOver) = (picture, nil, nil, picture.rings().map(\.ring), true)
    (drawn, passed, isWhole) = ([], [], true)
  }

  /// `sameWords`: VoiceOver said again what it said at the previous picture. `onPage`: of a web page, the only place where
  /// VoiceOver draws a box around each line of a text. In an app such boxes are the app's.
  init(_ picture: Picture, after previous: Sight, sameWords: Bool = false, onPage: Bool = false) {
    var (picture, previous) = (picture, previous)
    if previous.isBeforeVoiceOver, let top = picture.captionPanel(since: previous.picture) {
      // A line of the app that the panel cuts looks different now.
      previous = Sight(beforeVoiceOver: previous.picture.cut(at: top))
    }
    // A turned screen has another height.
    if picture.width == previous.picture.width { picture = picture.cut(at: previous.picture.height) }
    passed = Array((previous.passed + previous.drawn).suffix(40))
    let found = picture.rings()
    // Sharp corners alone are no proof: the page can have such a box. So one that was there before does not count.
    let lines = found.filter { onPage && $0.isLine && !previous.others.contains($0.ring) }.map(\.ring).sorted { $0.y < $1.y }
    if let first = lines.first, let last = lines.last, Self.isText(lines) {
      let (left, right) = (lines.map(\.x).min()!, lines.map { $0.x + $0.width }.max()!)
      visible = Ring(x: left, y: first.y, width: right - left, height: last.y + last.height - first.y)
      // One line alone: the others are where nothing can be seen.
      let pitch = zip(lines, lines.dropFirst()).map { $1.y - $0.y }.filter { $0 > first.height / 2 }.max()
      let end = Double(picture.height) / Double(picture.scale)
      isWhole = pitch.map { first.y - $0 > 0 && last.y + last.height + $0 < end } ?? false
      (self.picture, drawn, doubted, isBeforeVoiceOver) = (picture, lines, nil, false)
      // Without these lines, or a later text with a line at the same place would lose it.
      others = previous.others + found.filter { !$0.isLine && !previous.others.contains($0.ring) }.map(\.ring)
      return
    }
    let rings = found.filter { !onPage || !$0.isLine || previous.others.contains($0.ring) }
    let new = rings.filter { !previous.others.contains($0.ring) }
    var ring = new.count == 1 ? new[0].ring : nil
    // In doubt it has to have come around something that was already there.
    if let found = ring, rings.count > 1 || !new[0].isClear,
      !picture.equals(previous.picture, inside: found, without: [found] + previous.drawn)
    {
      ring = nil
    }
    // Then VoiceOver stayed, so the shape left in doubt is its ring. After other words it can be a line of the app.
    if sameWords, new.isEmpty, let doubted = previous.doubted, rings.contains(where: { $0.ring == doubted }),
      picture.equals(previous.picture, inside: doubted, without: [doubted])
    {
      ring = doubted
    }
    (self.picture, visible, isBeforeVoiceOver) = (picture, ring, false)
    (drawn, isWhole) = (ring.map { [$0] } ?? [], true)
    doubted = ring == nil && new.count == 1 ? new[0].ring : nil
    others = (previous.others + new.map(\.ring)).filter { $0 != ring }
  }

  /// Whether rings with sharp corners are the lines of one text: below each other. One line can have several parts.
  private static func isText(_ lines: [Ring]) -> Bool {
    zip(lines, lines.dropFirst()).allSatisfy { above, next in
      let isBelow = above.y + above.height <= next.y + 2 && next.y - above.y < 4 * max(above.height, next.height)
      let isBeside = above.x + above.width <= next.x + 2 || next.x + next.width <= above.x + 2
      return isBelow || isBeside && abs(above.y - next.y) < above.height / 2
    }
  }

  /// Whether nothing but VoiceOver's rings changed, below the status bar: so nothing scrolled either. A page can draw a line
  /// of its own around a link or a button that VoiceOver is or was on, right outside of the ring.
  func stoodStill(since previous: Sight, statusBar: Double) -> Bool {
    let (width, height) = (Double(picture.width / picture.scale), Double(picture.height / picture.scale))
    let screen = Ring(x: 0, y: statusBar, width: width, height: height - statusBar)
    return picture.equals(previous.picture, inside: screen, without: drawn + passed, margin: 8)
  }

  /// `nil` when it cannot be told. `statusBar` is its height in points: the clock in it does not count.
  func moved(since previous: Sight, statusBar: Double) -> Bool? {
    guard let visible, let before = previous.visible else { return nil }
    if visible == before {
      // A list can scroll by exactly one row.
      return picture.equals(previous.picture, from: Int(statusBar * Double(picture.scale))) ? false : nil
    }
    // Content that moves takes the ring along. Then one of the two places looks different.
    let rings = [before, visible]
    // The panel can hide what would look different, so then nothing else on the screen may change.
    let isHalfCovered = rings.contains(where: picture.isCut)
    let (width, height) = (Double(picture.width / picture.scale), Double(picture.height / picture.scale))
    let places = isHalfCovered ? [Ring(x: 0, y: statusBar, width: width, height: height - statusBar)] : rings
    return places.allSatisfy { picture.equals(previous.picture, inside: $0, without: drawn + previous.drawn) } ? true : nil
  }
}
