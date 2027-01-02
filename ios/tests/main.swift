// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Checks Ring.swift, Standstill.swift, NotReached.swift, Page.swift and VoiceLog.swift on the Mac; test-run.sh builds and starts this.
import CoreGraphics
import Foundation

typealias Drawing = (CGContext) -> Void

var failed = false

@MainActor
func check(_ name: String, _ passed: Bool) {
  print(passed ? "ok    \(name)" : "FAIL  \(name)")
  if !passed { failed = true }
}

// Frames and radii are in points, the widths of lines in pixels.
let screen = CGRect(x: 0, y: 0, width: 200, height: 200)
let button = CGRect(x: 40, y: 50, width: 100, height: 44)
let below = CGRect(x: 40, y: 120, width: 100, height: 44)

func grey(_ white: Double, alpha: Double = 1) -> CGColor {
  CGColor(srgbRed: white, green: white, blue: white, alpha: alpha)
}
let (black, white, red) = (grey(0), grey(1), CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
let yellow = CGColor(srgbRed: 1, green: 1, blue: 0, alpha: 1)

func pixels(_ frame: CGRect) -> CGRect { frame.applying(CGAffineTransform(scaleX: 3, y: 3)) }

/// Closed lines around a box, each from so many to so many pixels outside of it.
func lines(_ box: CGRect, radius: Double, _ lines: [(Double, Double, CGColor)]) -> Drawing {
  { context in
    for (outer, inner, color) in lines {
      for edge in [outer, inner] {
        let corner = radius == 0 ? 0 : radius * 3 + edge
        context.addPath(
          CGPath(
            roundedRect: box.insetBy(dx: -edge, dy: -edge), cornerWidth: corner, cornerHeight: corner, transform: nil))
      }
      context.setFillColor(color)
      context.fillPath(using: .evenOdd)
    }
  }
}

// VoiceOver's two kinds of ring, as measured.
func wideRing(_ frame: CGRect, dark: Bool = false, radius: Double = 8) -> Drawing {
  let (line, edge) = dark ? (white, black) : (black, white)
  return lines(pixels(frame), radius: radius, [(6, 3, edge), (3, -3, line), (-3, -6, edge)])
}
func narrowRing(_ frame: CGRect, dark: Bool = false) -> Drawing {
  let (line, edge) = dark ? (1.0, 0.0) : (0.0, 1.0)
  var box = pixels(frame)
  box = CGRect(x: box.minX - 5, y: box.minY - 5, width: box.width + 7, height: box.height + 7)
  return lines(
    box, radius: 4,
    [
      (3, 2, grey(edge, alpha: 0.5)), (2, 1, grey(edge)), (1, 0, grey(128 / 255)), (0, -5, grey(line)),
      (-5, -6, grey(line, alpha: 0.5)),
    ])
}
/// The 5-pixel ring of a frame that ends `part` of a pixel further on these sides: VoiceOver draws it at its true place.
func softRing(
  _ frame: CGRect, _ part: Double, _ sides: [CGRectEdge] = [.maxXEdge], dark: Bool = false, tint: CGColor? = nil
) -> Drawing {
  let shift = part < 0.5 ? part : part - 1
  let (line, edge) = dark ? (1.0, 0.0) : (0.0, 1.0)
  let covered = 0.5 + shift
  let box = pixels(frame)
  return { context in
    narrowRing(frame, dark: dark)(context)
    for side in sides {
      let isFirst = side == .minXEdge || side == .minYEdge
      let isUpright = side == .minXEdge || side == .maxXEdge
      let part = isFirst ? 1 - covered : covered
      for (away, color) in [
        (isFirst ? 5.0 : 2.0, tint ?? grey(edge + (line - edge) * part)), (isFirst ? -1 : -4, nil),
      ] {
        let area = box.insetBy(dx: isUpright ? -away - 1 : 8, dy: isUpright ? 8 : -away - 1)
        context.setFillColor(color ?? grey(line, alpha: 1 - part))
        context.fill([area.divided(atDistance: 1, from: side).slice])
      }
    }
  }
}
func border(_ frame: CGRect) -> Drawing { lines(pixels(frame), radius: 8, [(0, -6, black)]) }
func fill(_ frame: CGRect, _ color: CGColor = black) -> Drawing {
  { context in
    context.setFillColor(color)
    context.fill([pixels(frame)])
  }
}

@MainActor
func picture(_ drawings: [Drawing], on background: CGColor = white, dark: Bool = false, height: Int = 600) -> Picture {
  let context = CGContext(
    data: nil, width: height == 600 ? 600 : 700, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  context.translateBy(x: 0, y: CGFloat(height))
  context.scaleBy(x: 1, y: -1)
  for draw in [fill(screen, background)] + drawings { draw(context) }
  return Picture(context.makeImage()!, scale: 3, isDark: dark)!
}

func ring(_ frame: CGRect) -> Ring { Ring(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height) }

extension Picture {
  var clearRings: [Ring] { rings().filter(\.isClear).map(\.ring) }
}

print("# Every kind of ring, light and dark")
let disc = CGRect(x: 70, y: 60, width: 60, height: 60)
let wide = CGRect(x: 0, y: 50, width: 200, height: 44)
for (name, frame, draw) in [
  ("6 pixels", button, { wideRing(button, dark: $0) }),
  ("6 pixels, a circle", disc, { wideRing(disc, dark: $0, radius: 30) }),
  ("6 pixels, cut off", wide, { wideRing(wide, dark: $0) }),
  ("5 pixels", button, { narrowRing(button, dark: $0) }),
  ("5 pixels, cut off", wide, { narrowRing(wide, dark: $0) }),
] as [(String, CGRect, (Bool) -> Drawing)] {
  let found = [white, black, red].flatMap { color in
    [false, true].map { picture([draw($0)], on: color, dark: $0).clearRings }
  }
  check(name, found.allSatisfy { $0 == [ring(frame)] })
}
let text = (0..<5).map { fill(CGRect(x: 50 + Double($0) * 15, y: button.maxY - 12, width: 3, height: 12)) }
check("5 pixels, black text touches it", picture(text + [narrowRing(button)]).clearRings == [ring(button)])

let parts = [0.07, 0.3, 0.49, 0.52, 0.7, 0.8, 0.98]
for (name, sides) in [
  ("right", [.maxXEdge]), ("left", [.minXEdge]), ("top", [.minYEdge]), ("bottom", [.maxYEdge]),
  ("left and right", [.minXEdge, .maxXEdge]),
] as [(String, [CGRectEdge])] {
  check(
    "5 pixels, between two pixels: \(name)",
    parts.allSatisfy { part in
      [false, true].allSatisfy { dark in
        let found = picture([softRing(button, part, sides, dark: dark)], on: red, dark: dark).rings()
        return found.map(\.ring) == [ring(button)] && !found[0].isClear
      }
    })
}

/// Two strips of one pixel along a side of the ring, both from so many to so many pixels from a corner, `away` from its line.
func strips(_ side: CGRectEdge, away: Double, _ range: ClosedRange<Double>, _ color: CGColor) -> Drawing {
  let box = pixels(button)
  let line = CGRect(x: box.minX - 5, y: box.minY - 5, width: box.width + 7, height: box.height + 7)
  let isUpright = side == .minXEdge || side == .maxXEdge
  let row = line.insetBy(dx: isUpright ? -away - 1 : 0, dy: isUpright ? 0 : -away - 1)
    .divided(atDistance: 1, from: side).slice
  return { context in
    context.setFillColor(color)
    for end in isUpright ? [CGRectEdge.minYEdge, .maxYEdge] : [.minXEdge, .maxXEdge] {
      let rest = row.divided(atDistance: range.lowerBound, from: end).remainder
      context.fill([rest.divided(atDistance: range.upperBound - range.lowerBound, from: end).slice])
    }
  }
}
check(
  "5 pixels, exactly half a pixel off at the top and the bottom: both are 6 wide there",
  picture([softRing(button, 0.5, [.minYEdge, .maxYEdge])]).rings().map(\.ring)
    == [Ring(x: 40, y: 149.0 / 3, width: 100, height: 133.0 / 3)])
let largeCorners = [strips(.maxXEdge, away: -1, 0...18, grey(0.02)), strips(.maxXEdge, away: 0, 18...30, grey(0.93))]
check(
  "5 pixels, between two pixels: large round corners that bend into the side",
  picture([softRing(button, 0.52)] + largeCorners).rings().map(\.ring) == [ring(button)])
check(
  "5 pixels, between two pixels: corners that fill the next pixel",
  [(.minXEdge, 0.54), (.minYEdge, 0.54), (.maxXEdge, 0.46), (.maxYEdge, 0.46)].allSatisfy { side, part in
    picture([softRing(button, part, [side]), strips(side, away: 0, 18...19, black)]).rings().map(\.ring)
      == [ring(button)]
  })

print("# No ring")
for (name, drawings) in [
  ("a line with a gap", [border(button), fill(CGRect(x: 70, y: 45, width: 40, height: 10), white)]),
  ("a border of a red button", [fill(button.insetBy(dx: 1, dy: 1), red), border(button)]),
  ("a border on light grey", [fill(screen, grey(0.95)), border(button)]),
  ("a table", [border(button), fill(CGRect(x: 40, y: 64, width: 100, height: 2))]),
  ("a line around the screen", [lines(pixels(screen), radius: 0, [(0, -6, black)])]),
] as [(String, [Drawing])] {
  check(name, picture(drawings).clearRings.isEmpty)
}
let hairline = lines(pixels(button), radius: 8, [(1, 0, grey(0.8))])
for (name, drawings) in [
  (
    "a border of 5 pixels with a soft edge",
    [lines(pixels(button).insetBy(dx: 0.3, dy: 0.3), radius: 8, [(0, -5, black)])]
  ),
  ("a black card with a grey line around it", [fill(button), hairline]),
  (
    "a black border that ends between two pixels",
    [lines(pixels(button).divided(atDistance: 299.6, from: .minXEdge).slice, radius: 8, [(0, -6, black)])]
  ),
  ("three sides between two pixels", [softRing(button, 0.3, [.minXEdge, .maxXEdge, .minYEdge])]),
  ("a border with two black dots outside", [border(button), strips(.maxXEdge, away: -2, 35...36, black)]),
  ("a line of 4 pixels", [lines(pixels(button), radius: 4, [(2, 1, white), (1, 0, grey(128 / 255)), (0, -4, black)])]),
  ("a soft side with larger corners", [softRing(button, 0.52), strips(.maxXEdge, away: -1, 0...25, grey(0.02))]),
  ("a pill", [lines(pixels(button), radius: 20, [(2, 1, white), (1, 0, grey(128 / 255)), (0, -5, black)])]),
  (
    "a black bar with a grey line above and below it",
    [fill(button.insetBy(dx: 0, dy: -1.0 / 3), grey(128 / 255)), fill(button)]
  ),
  ("a side without white next to the grey", [softRing(button, 0.3), strips(.maxXEdge, away: 1, 0...151, grey(0.8))]),
  (
    "a line whose left side is only in the row that sticks out",
    [
      lines(CGRect(x: 1, y: 99, width: 300, height: 102), radius: 0, [(0, -6, black)]),
      { context in
        context.setFillColor(grey(0.05))
        context.fill([CGRect(x: 0, y: 99, width: 301, height: 1)])
        context.setFillColor(black)
        context.fill([CGRect(x: 0, y: 99, width: 40, height: 1), CGRect(x: 200, y: 99, width: 30, height: 1)])
      },
    ]
  ),
  (
    "a line with four sides in the grey of the ring and larger corners",
    [narrowRing(button)] + [CGRectEdge.minXEdge, .maxXEdge].map { strips($0, away: -1, 0...18, grey(0.02)) }
  ),
  ("a side in almost the grey of the ring", [narrowRing(button), strips(.maxXEdge, away: 0, 30...40, grey(0.55))]),
  ("a side in a color", [softRing(button, 0.3, tint: CGColor(srgbRed: 0.5, green: 0.6, blue: 0.5, alpha: 1))]),
  (
    "a side in two greys",
    [softRing(button, 0.3), fill(CGRect(x: 140 + 2.0 / 3, y: 60, width: 1.0 / 3, height: 5), grey(0.7))]
  ),
] as [(String, [Drawing])] {
  check(name, picture(drawings).rings().isEmpty)
}

print("# Which ring is VoiceOver's, and whether it moved")
@MainActor
func look(_ drawings: [Drawing], after previous: Sight, sameWords: Bool = false, onPage: Bool = false) -> Sight {
  Sight(picture(drawings), after: previous, sameWords: sameWords, onPage: onPage)
}
let empty = Sight(beforeVoiceOver: picture([]))
for (name, element, draw) in [
  ("bordered buttons, 6 pixels", border, { wideRing($0) }), ("bordered buttons, 5 pixels", border, { narrowRing($0) }),
  ("black buttons, 5 pixels", { fill($0) }, { narrowRing($0) }),
] as [(String, (CGRect) -> Drawing, (CGRect) -> Drawing)] {
  let buttons = [element(button), element(below)]
  let first = look(buttons + [draw(button)], after: Sight(beforeVoiceOver: picture(buttons)))
  let second = look(buttons + [draw(below)], after: first)
  check(
    name, first.ring == ring(button) && second.ring == ring(below) && second.moved(since: first, statusBar: 0) == true)
}
check("none when two are new", look([wideRing(button), wideRing(below)], after: empty).ring == nil)
check(
  "none when a black button and a border scroll into view",
  look([fill(button), narrowRing(button), border(below)], after: empty).ring == nil)
let inDoubt = [fill(button), narrowRing(button)]
let doubt = look(inDoubt, after: empty)
check("none when a black button is new too", doubt.ring == nil)
check(
  "but in the next picture, when nothing changed and VoiceOver said the same",
  look(inDoubt, after: doubt, sameWords: true).ring == ring(button) && look(inDoubt, after: doubt).ring == nil)

func row(_ frame: CGRect, _ color: CGColor) -> Drawing { fill(frame.insetBy(dx: 10, dy: 10), color) }
let newRow = [row(button, red), softRing(button, 0.3)]
check(
  "a ring between two pixels: only around what was there",
  look(newRow, after: empty).ring == nil
    && look(newRow, after: Sight(beforeVoiceOver: picture([row(button, red)]))).ring == ring(button))
for (name, before, after, expected) in [
  (
    "only the status bar changes", [narrowRing(button)],
    [narrowRing(button), fill(CGRect(x: 10, y: 5, width: 20, height: 10))], false
  ),
  (
    "the list scrolls below the ring", [row(button, red), narrowRing(button)],
    [row(button, grey(0.5)), narrowRing(button)], nil
  ),
  (
    "the ring moves along with its row", [row(below, red), narrowRing(below)], [row(button, red), narrowRing(button)],
    nil
  ),
] as [(String, [Drawing], [Drawing], Bool?)] {
  let first = look(before, after: empty)
  check(name, first.ring != nil && look(after, after: first).moved(since: first, statusBar: 20) == expected)
}

print("# A text on a web page with several lines, and a page that scrolls")
/// Sharp corners, as VoiceOver draws them around each line.
func lineRing(_ frame: CGRect) -> Drawing {
  lines(pixels(frame), radius: 0, [(6, 3, white), (3, -3, black), (-3, -6, white)])
}
let textLines = [(160.0, 40.0), (150, 68), (60, 96)].map { CGRect(x: 20, y: $1, width: $0, height: 20) }
let inks = [fill(CGRect(x: 24, y: 44, width: 90, height: 8), red), fill(CGRect(x: 24, y: 128, width: 30, height: 9), red)]
let paper = Sight(beforeVoiceOver: picture(inks))
let onText = look(inks + textLines.map(lineRing), after: paper, onPage: true)
check("several lines: the box around them all", onText.ring == Ring(x: 20, y: 40, width: 160, height: 76))
check("one line of several: no ring", look(inks + [lineRing(textLines[0])], after: paper, onPage: true).ring == nil)
let halves = [20.0, 90].map { CGRect(x: $0, y: 40, width: 60, height: 20) }
check("one line in two parts: no ring", look(inks + halves.map(lineRing), after: paper, onPage: true).ring == nil)
check(
  "one line in two parts, and a line below it",
  look(inks + (halves + [textLines[2].offsetBy(dx: 0, dy: -28)]).map(lineRing), after: paper, onPage: true).ring
    == Ring(x: 20, y: 40, width: 130, height: 48))
check(
  "several lines, and the next can be under the edge, or the one before above it: no ring",
  [70.0, -65].allSatisfy { y in
    look(inks + textLines[1...].map { lineRing($0.offsetBy(dx: 0, dy: y)) }, after: paper, onPage: true).ring == nil
  })
check(
  "boxes that are far apart are no text",
  look(inks + [textLines[0], textLines[0].offsetBy(dx: 0, dy: 110)].map(lineRing), after: paper, onPage: true).ring == nil)
check(
  "boxes with sharp corners that were there before are no text",
  look(textLines.map(lineRing) + [narrowRing(below)], after: Sight(beforeVoiceOver: picture(textLines.map(lineRing))), onPage: true)
    .ring == ring(below))
/// Two cards of an app with sharp corners that scroll, and VoiceOver on something in the second one.
let cards = [0.0, -14].map { y in
  [64.0, 108].map { lineRing(CGRect(x: 20, y: $0 + y, width: 160, height: 32)) }
}
let scrolledCards = [false, true].map { onPage in
  let before = look(cards[0], after: Sight(beforeVoiceOver: picture(cards[0])), onPage: onPage)
  return look(cards[1] + [narrowRing(CGRect(x: 40, y: 98, width: 60, height: 20))], after: before, onPage: onPage).ring
}
check("the cards of an app that scrolled are no text", scrolledCards[0] == nil && scrolledCards[1] != nil)
let onOther = look(inks + [narrowRing(CGRect(x: 20, y: 124, width: 60, height: 20))], after: onText, onPage: true)
check("the page stood still when only the rings changed", onOther.stoodStill(since: onText, statusBar: 20))
check(
  "also when the clock did",
  look(inks + [fill(CGRect(x: 10, y: 5, width: 20, height: 10))], after: paper).stoodStill(since: paper, statusBar: 20))
let outline = lines(pixels(CGRect(x: 20, y: 124, width: 60, height: 20)), radius: 8, [(18, 12, CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))])
let focused = look(inks + [outline, narrowRing(CGRect(x: 20, y: 124, width: 60, height: 20))], after: onText, onPage: true)
let pastIt = look(inks + [outline] + textLines.map(lineRing), after: focused, onPage: true)
check(
  "also when that line goes away only at the stop after the next one",
  look(inks + [narrowRing(CGRect(x: 100, y: 124, width: 60, height: 20))], after: pastIt, onPage: true).stoodStill(since: pastIt, statusBar: 20))
check(
  "also when the page draws its own line around the element, but not for a change further away",
  focused.stoodStill(since: onText, statusBar: 20)
    && !look(inks + [fill(CGRect(x: 20, y: 154, width: 60, height: 2)), narrowRing(CGRect(x: 20, y: 124, width: 60, height: 20))], after: onText, onPage: true)
      .stoodStill(since: onText, statusBar: 20))
check(
  "but not when it scrolled by one pixel",
  !look([fill(CGRect(x: 24, y: 44 - 1.0 / 3, width: 90, height: 8), red), inks[1]], after: paper)
    .stoodStill(since: paper, statusBar: 20))

print("# With iOS's Caption Panel, from 160 down")
func panel(word: Int) -> Drawing {
  { context in
    fill(CGRect(x: 0, y: 160, width: 200, height: 40), grey(0.2, alpha: 0.9))(context)
    for index in 0..<8 {
      fill(CGRect(x: 20 + index * 20, y: 170, width: 12, height: 20), index == word ? yellow : white)(context)
    }
  }
}
let (tab, nextTab) = (CGRect(x: 10, y: 140, width: 80, height: 36), CGRect(x: 110, y: 140, width: 80, height: 36))
let covered = CGRect(x: 40, y: 166, width: 100, height: 30)
for (name, app, from, to, expected, expectedRing) in [
  ("another word is no move", [], button, button, false, ring(button)),
  ("from one half covered element to the next", [], tab, nextTab, true, nil),
  ("staying on a half covered element", [], tab, tab, false, nil),
  ("from a half covered element to a covered one", [], tab, covered, nil, nil),
  ("a half covered border is no ring", [border(CGRect(x: 20, y: 110, width: 160, height: 80))], covered, covered, nil, nil),
] as [(String, [Drawing], CGRect, CGRect, Bool?, Ring?)] {
  let first = look(app + [narrowRing(from), panel(word: 1)], after: Sight(beforeVoiceOver: picture(app)))
  let clock = fill(CGRect(x: 10, y: 5, width: 20, height: 10))
  let second = look(app + [clock, narrowRing(to), panel(word: 2)], after: first)
  check(name, second.moved(since: first, statusBar: 20) == expected && second.ring == expectedRing)
}
let scrolling = [0.0, 5].map { y in
  [row(button.offsetBy(dx: 0, dy: y), red), narrowRing(tab.offsetBy(dx: 0, dy: y)), panel(word: 1)]
}
let beforeScroll = look(scrolling[0], after: empty)
check(
  "a half covered element that scrolls is no move",
  look(scrolling[1], after: beforeScroll).moved(since: beforeScroll, statusBar: 0) == nil)
let bottom = CGRect(x: 0, y: 150, width: 200, height: 50)
check("no panel: the ring of an element at the bottom", look([narrowRing(bottom)], after: empty).ring == ring(bottom))
check(
  "no panel: the screen was turned and turned back",
  look([narrowRing(below)], after: Sight(picture([], height: 300), after: empty)).ring == ring(below))
let bar = fill(CGRect(x: 0, y: 160, width: 200, height: 40))
check(
  "no panel: a dark bar that was there before",
  look([bar, narrowRing(tab)], after: Sight(beforeVoiceOver: picture([bar]))).ring == ring(tab))
check(
  "no panel: a dark bar that comes later",
  look([bar, narrowRing(tab)], after: look([narrowRing(button)], after: empty)).ring == ring(tab))
for (name, change) in [
  ("a light bar", fill(CGRect(x: 0, y: 160, width: 200, height: 40), grey(0.93))),
  ("a sheet of 110 points", fill(CGRect(x: 0, y: 90, width: 200, height: 110))),
  ("a block that is not as wide as the screen", fill(CGRect(x: 15, y: 160, width: 170, height: 40))),
  ("something else changes right above it", { context in
    fill(CGRect(x: 120, y: 150, width: 20, height: 10), red)(context)
    panel(word: 1)(context)
  }),
] as [(String, Drawing)] {
  check("no panel: \(name)", picture([change]).captionPanel(since: picture([])) == nil)
}

print("# The end of the walk: T moved, S stayed, N cannot be told, then what VoiceOver says")
for (moves, expected) in [
  ("TA TA TA SA SA", "stayed 5"), ("Tb Sb Sc Td Sd Sd", "stayed 6"), ("T- N- N- N-", "silent 4"),
  ("Tb Sb Nb Sb Nb", "repeat 5"), ("TB NB SC NC ND TE SE SE", "stayed 8"),
] {
  var standstill = Standstill(heard: "A")
  var ends: [String] = []
  for (index, move) in moves.split(separator: " ").enumerated() {
    standstill.add(
      move.hasSuffix("-") ? nil : String(move.dropFirst()), moved: ["T": true, "S": false][move.prefix(1)])
    if let reason = standstill.end(maxRepeats: 2, maxSilent: 3) { ends.append("\(reason) \(index + 1)") }
  }
  check("\(moves): \(expected)", ends.first == expected)
}

let standstill = Standstill(heard: "A")
check(
  "staying on a half covered element is sure only with the same words",
  standstill.checked(false, text: "A", ring: nil) == false && standstill.checked(false, text: "B", ring: nil) == nil
    && standstill.checked(false, text: "B", ring: ring(button)) == false)

print("# What the walk did not reach, above its ring and below it")
func element(
  _ type: String?, _ label: String = "Save", _ frame: CGRect? = CGRect(x: 40, y: 20, width: 100, height: 40),
  _ children: [TreeElement] = []
) -> TreeElement {
  TreeElement(type: type, label: label, identifier: "id", frame: frame, children: children)
}
func notReached(
  _ elements: [TreeElement], _ end: NotReached.End = .before,
  from stop: Ring? = ring(CGRect(x: 0, y: 80, width: 200, height: 40)),
  statusBar: Double = 0, rings: [Ring] = [], heard: [String] = [], screen: CGRect? = screen
) -> [String] {
  NotReached.elements(
    end, stop, in: element("application", "App", screen, elements), statusBar: statusBar, rings: rings, heard: heard
  ).map(\.label)
}
func at(_ y: Double, x: Double = 40, height: Double = 40) -> TreeElement {
  element("button", "Save", CGRect(x: x, y: y, width: 100, height: height))
}
let kinds = """
  button radioButton checkBox disclosureTriangle popUpButton comboBox menuButton toolbarButton slider segmentedControl \
  pickerWheel switch toggle link searchField staticText textField secureTextField textView menuItem stepper tab
  """.components(separatedBy: " ")
check("every control and text", kinds.allSatisfy { notReached([element($0), element($0, "Go", at(20).frame, [at(20)])]) == ["Save", "Go"] })
check(
  "no image, other, cell or unknown type",
  ["image", "other", "cell", nil].allSatisfy { notReached([element($0)]) == [] })
check("no blank label", notReached([element("button", " \n")]) == [])
check("no unknown frame", notReached([element("button", "Save", nil)]) == [])
check("no empty frame", notReached([at(20, height: 0)]) == [])
check("no element partly off the screen", notReached([at(-1), at(20, x: 101)]) == [])
check(
  "no element that is partly behind the status bar",
  notReached([at(20)], statusBar: 21) == [] && notReached([at(20)], statusBar: 20) == ["Save"])
check(
  "nothing that sticks out of what scrolls",
  ["table", "collectionView", "scrollView", "webView", "other"].map {
    notReached([element($0, "", CGRect(x: 0, y: 30, width: 200, height: 170), [at(20)])])
  } == [[], [], [], [], ["Save"]] && notReached([element("table", "", nil, [at(20)])]) == ["Save"])
check("nothing without the frame of the screen", notReached([at(20)], screen: nil) == [])
check("above, with 1 point of overlap", notReached([at(41)]) == ["Save"] && notReached([at(41.5), at(130)]) == [])
check(
  "below, with 1 point of overlap",
  notReached([at(119)], .after) == ["Save"] && notReached([at(118.5), at(20)], .after) == [])
check("nothing without a ring", notReached([at(20), at(130)], from: nil) == [])
for (name, types, label, expected) in [
  ("nothing inside a control, text or cell", ["button", "staticText", "cell"], "", []),
  ("nothing inside a labelled other or image", ["other", "image", nil], "Card", []),
  ("inside an other without a label", ["other", nil], " ", ["Save"]),
  (
    "inside a labelled container",
    [
      "window", "navigationBar", "toolbar", "tabBar", "table", "collectionView", "scrollView", "webView", "alert",
      "sheet",
    ],
    "Main", ["Save"]
  ),
  ("nothing inside the keyboard, status bar or scroll bars", ["keyboard", "statusBar", "scrollBar"], "", []),
] as [(String, [String?], String, [String])] {
  check(name, types.allSatisfy { notReached([element($0, label, screen, [element("button")])]) == expected })
}
check(
  "not when a ring was around its center",
  notReached([at(20)], rings: [ring(CGRect(x: 80, y: 30, width: 20, height: 20))]) == []
    && notReached([at(20)], rings: [ring(CGRect(x: 40, y: 20, width: 40, height: 40))]) == ["Save"])
check(
  "not when it was heard, in any case, spacing and punctuation",
  notReached([element("button", "Save,  my\nWork")], heard: ["Selected save , my  work, Button"]) == []
    && notReached([element("button"), element("button", "Row 5")], heard: ["Cancel, Button", "Row 6"]) == ["Save", "Row 5"])
check(
  "a label without letters is heard as it is",
  notReached([element("button", "+")], heard: ["+ Button"]) == []
    && notReached([element("button", "+")], heard: ["Plus Button"]) == ["+"])
let long = "Save " + String(repeating: "my work ", count: 9)
for (name, utterance, expected) in [
  ("not when the first part was heard and the rest cut off at 64", String(("Selected " + long).prefix(64)), []),
  ("the same with an emoji, which counts for two", String(("\u{1F600} " + long).prefix(63)), []),
  ("a first part of less than 64 is another element", "Selected Save my", [long]),
  ("a cut text that only ends in the letter it begins with", String(repeating: "x", count: 63) + "s", [long]),
] {
  check(name, notReached([element("staticText", long)], heard: [utterance]) == expected)
}
check("nothing at both ends is nil", NotReached(before: [], after: []) == nil)

func tree(_ elements: TreeElement...) -> TreeElement {
  element("application", "App", screen, [element("other", "", screen, elements)])
}
func named(_ label: String, _ y: Double, type: String = "button") -> TreeElement {
  element(type, label, CGRect(x: 40, y: y, width: 100, height: 40))
}
func summary(_ trail: Trail, _ reason: String, _ after: TreeElement) -> [[String]]? {
  trail.notReached(reason, in: after).map { [$0.before.map(\.label), $0.after.map(\.label)] }
}
let (back, title, send) = (named("Back", 10), named("Title", 80), named("Send", 150))
var trail = Trail()
trail.start("Title", ring: ring(title.frame!))
check("no tree: not late", !trail.seemsLate && summary(trail, "stayed", tree(back, title)) == nil)
trail.before = tree(back, title, send)
check(
  "both ends of a walk that was only on the title",
  summary(trail, "stayed", tree(back, title, send)) == [["Back"], ["Send"]])
check("nothing below at the limit", summary(trail, "limit", tree(back, title, send)) == [["Back"], []])
check(
  "nothing above that went away, scrolled or became something else",
  [[], [named("Back", 12)], [named("Close", 10)], [named("Back", 10, type: "link")]]
    .allSatisfy { summary(trail, "stayed", element("application", "App", screen, $0 + [title])) == nil })
for (name, words, place) in [("words", "Back", nil), ("ring", nil, ring(back.frame!))] as [(String, String?, Ring?)] {
  var later = trail
  later.add(words, ring: place)
  check("not what a later stop was on, by its \(name) alone", summary(later, "limit", tree(back, title)) == nil)
}
trail.statusBar = 11
check("nothing behind the status bar", !trail.seemsLate)
trail.statusBar = 0
check("late with an element above", trail.seemsLate)
trail.start("Back", ring: ring(back.frame!))
check(
  "a new start counts, and not what was before it",
  !trail.seemsLate && summary(trail, "stayed", tree(back, title)) == [[], ["Title"]])
trail.add("Title", ring: nil)
check("nothing below when the last stop has no ring", summary(trail, "stayed", tree(back, title, send)) == nil)
trail.add("Send", ring: ring(send.frame!))
check("nothing when every element had its stop", summary(trail, "stayed", tree(back, title, send)) == nil)

print("# What is the page, and what is Safari's")
func web(_ children: [TreeElement]) -> TreeElement { element("webView", "", screen, children) }
let barBack = element("button", "Back", CGRect(x: 10, y: 170, width: 24, height: 24))
let pageBack = element("link", "Back", CGRect(x: 10, y: 60, width: 50, height: 20))
let scrollBar = element("other", "Vertical scroll bar, 2 pages", CGRect(x: 190, y: 0, width: 10, height: 200))
func safari(_ content: [TreeElement], bar: TreeElement = barBack) -> TreeElement {
  element("application", "Safari", screen, [web([web([web(content), scrollBar])]), element("other", "", screen, [bar])])
}
func place(_ element: TreeElement, id: String = "0x1", label: String? = nil) -> VoiceLog.Place {
  VoiceLog.Place(id: id, label: label ?? element.label, frame: element.frame!)
}
let framed = safari([element("staticText", "Shop"), web([element("button", "Pay")]), pageBack])
let shop = Page(in: framed)!
check("the page is the innermost web view, with its frames and not the scroll bars", shop.root.children.map(\.label) == ["Shop", "", "Back"])
check("an empty page, as below Safari's start page", Page(in: safari([element("other", " ")]))!.isEmpty && !shop.isEmpty)
check("no page without a web view", Page(in: tree(barBack)) == nil)
check(
  "Safari's button and the page's, with the same words: by their places",
  shop.isControl("Back Button", place(barBack)) == true && shop.isControl("Back Link", place(pageBack)) == nil)
let plain = Page(in: safari([element("staticText", "Shop")]))!
let movedBar = barBack.frame!.offsetBy(dx: 0, dy: 9)
let atMoved = VoiceLog.Place(id: "0x1", label: "Back", frame: movedBar)
check("the words of Safari's, at another place: the tree is too old", plain.isControl("Back Button", atMoved) == nil)
check(
  "with a new tree: the page's only when the page has these words",
  plain.isControl("Back Button", atMoved, isNew: true) == true && shop.isControl("Back Button", atMoved, isNew: true) == false)
check(
  "a page without elements, as one too large for Apple: only the place counts",
  Page(in: safari([element(nil, "", .zero)]))!.isControl("Back Button", atMoved, isNew: true) == false
    && Page(in: safari([element(nil, "", .zero)]))!.isControl("Back Button", place(barBack), isNew: true) == true)
check("a scroll bar that now counts more pages", shop.isControl("x", place(scrollBar, label: "Vertical scroll bar, 9 pages")) == true
    && shop.isControl("x", VoiceLog.Place(id: "0x1", label: "Back, 2", frame: barBack.frame!)) == false)
check("something else of the page", shop.isControl("Shop", place(element("staticText", "Shop"))) == false)
check(
  "without a place: by the words, and what the page has too is the page's",
  plain.isControl("Back Button", nil) == true && shop.isControl("Back Button", nil) == false
    && plain.isControl("Shop", nil) == false && plain.isControl(nil, nil) == false)
check("words of the page that only begin like Safari's", Page(in: safari([element("link", "Back to the shop")]))!.isControl("Back to the shop Link", nil) == false)

// As Safari has it: in its outer web view, next to the page, which is empty then.
let dialog = TreeElement(type: "other", label: "", identifier: "SFDialogView", frame: screen, children: [
  element("staticText", "", screen, [element("textView", "", screen, [element("textView", " Are you  still there?"), scrollBar])]),
  element("button", "Close", screen, [element("staticText", "Close")]),
])
let asking = element("application", "Safari", screen, [
  web([dialog, web([web([element(nil, "", .zero)]), scrollBar])]), element("other", "", screen, [barBack]),
])
check(
  "what Safari asks over the page: its texts, without its buttons",
  Page.question(in: asking) == "Are you still there?"
    && Page.question(in: element("application", "Safari", screen, [web([element("other", "", screen, [dialog])])])) == "Are you still there?"
    && Page.question(in: element("application", "Safari", screen, [element("sheet", "Share"), web([])])) == "Share")
check(
  "and without control characters, which a terminal would obey",
  Page.question(in: element("alert", "Hi\u{1b}]0;x\u{7}\u{9b}31m there")) == "Hi]0;x31m there")
check(
  "but nothing of the page itself, such as an alert with a name of its own",
  Page.question(in: safari([element("alert", "Saved")])) == nil && Page.question(in: framed) == nil)
check("the page has no elements then", Page(in: asking)?.hasElements == false && shop.hasElements && Page(in: safari([element("image", "")]))!.hasElements)

let titled = web([element("other", "Shop", screen, [element("other", "main", screen, [element("other", "Prices", at(20).frame, [at(20)]), at(130)])])])
check(
  "what was not reached on a page: also in parts with a name, but not in an app",
  NotReached.elements(.after, ring(at(60).frame!), in: titled, statusBar: 0, rings: [], heard: []).map(\.label) == ["Save"]
    && notReached(titled.children, .after, from: ring(at(60).frame!)) == [])
let low = element("webView", "", CGRect(x: 0, y: 62, width: 200, height: 138), [at(62)])
check(
  "the status bar is at the top of the screen, also when the page begins below it or behind it",
  [(62.0, ["Save"]), (63, []), (20, ["Save"])].allSatisfy { bar, expected in
    NotReached.elements(.before, ring(CGRect(x: 0, y: 110, width: 200, height: 40)), in: low, statusBar: bar, rings: [], heard: [])
      .map(\.label) == expected
  })

print("# VoiceOver's log")
let noon = ISO8601DateFormatter().date(from: "2027-01-01T12:00:00+01:00")!
func line(_ message: String, at seconds: Double = 1) -> Data {
  let time = "2027-01-01 12:00:" + String(format: "%09.6f", seconds) + "+0100"
  return try! JSONSerialization.data(withJSONObject: ["eventMessage": message, "timestamp": time])
}
func moves(from id: String? = "0x1", at seconds: Double = 1) -> Data {
  let from = id.map { "current=VOTElement 0x9 { <AXUIElement: \($0)> } Order {{16, 122}, {44, 23}} com.example.app" } ?? "current=(null)"
  return line("ElementMovement decision: cmd=VOTEventCommandNextElement \(from) finger={0, 0}", at: seconds)
}
func says(_ parts: String..., queued: Bool = false) -> Data {
  line("SEND req:[0x1] OutputRequest:" + parts.map { "\nAction: '\($0)'" }.joined() + (queued ? "\nDoes not interrupt" : ""))
}
func comes(_ id: String, _ label: String = "Pay") -> Data {
  line("Will set element: VOTElement 0x8 { <AXUIElement: \(id)> } \(label) {{165.66666666666669, 806}, {7e1, 20.5}} com.example.app")
}
func answer(_ lines: [Data], to text: String?, heard: String? = "Order", since: Double = 1) -> VoiceLog.Answer? {
  VoiceLog.answer(in: lines.compactMap(VoiceLog.note), to: text, since: noon.addingTimeInterval(since), heard: heard)
}
let sentence = "On Friday we close at noon, because 'the market' is there and the whole road is closed."
let cut = String(sentence.prefix(64))
let whole = answer([moves(), says(sentence, "", "Link"), comes("0x2", sentence)], to: cut)
check(
  "a cut text is whole, with quotes in it, and VoiceOver moved",
  whole?.words == sentence + " Link" && whole?.moved == true
    && whole?.place?.frame == CGRect(x: 165.66666666666669, y: 806, width: 70, height: 20.5) && whole?.place?.label == sentence)
check(
  "and the app of the element, when the log has one",
  whole?.place?.app == "com.example.app"
    && answer([moves(), says("Pay"), line("Will set element: VOTElement 0x8 { <AXUIElement: 0x2> } Pay {{1, 2}, {3, 4}}")], to: "Pay")?.place?.app == nil)
check("the same element again: unknown, as Apple's address can be used twice", answer([moves(), says("Pay"), comes("0x1")], to: "Pay")?.moved == nil)
check("no new element, and the same words: stayed", answer([moves(), says("Order")], to: "Order")?.moved == false)
check("no new element, and other words: unknown", answer([moves(), says("Order, 2")], to: "Order, 2")?.moved == nil)
check("a move from nowhere: unknown", answer([moves(from: nil), says("Pay"), comes("0x2")], to: "Pay")?.moved == nil)
let live = answer([says("Early", queued: true), moves(), says("Pay"), comes("0x2"), says("Late", queued: true)], to: "Late")
check(
  "what is said by itself: apart, before the move and after it, also when Apple's call gave that",
  live?.words == "Pay" && live?.before == ["Early"] && live?.after == ["Late"])
check("a queued text before the element's words is not the element's", answer([moves(), says("Late", queued: true), says("Pay"), comes("0x2")], to: "Pay")?.words == "Pay")
let loaded = answer([moves(), says("Pay", "Button"), comes("0x2")], to: "Web page loaded")
check("a text that the log does not have: by the label of the element", loaded?.words == "Pay Button" && loaded?.after == ["Web page loaded"])
check("nothing when neither fits", answer([moves(), says("Pay"), comes("0x2", "")], to: "Web page loaded") == nil)
check("a label without text explains nothing", answer([moves(), says("Pay"), comes("0x2", " ")], to: "Web page loaded") == nil)
check("nor does one that is not in the words", answer([moves(), says("Pay"), comes("0x2", "Help")], to: "Web page loaded") == nil)
check("Apple's call gave what was said before the move", answer([says("Early", queued: true), moves(), says("Pay"), comes("0x2", "")], to: "Early")?.words == "Pay")
check("nothing without words", answer([moves(), comes("0x2")], to: "Pay") == nil && answer([moves(), comes("0x2")], to: "Order") == nil)
let quiet = answer([moves()], to: "Order", heard: "Order, 20 euros")
check("staying without a word: what was said before, whole", quiet?.words == "Order, 20 euros" && quiet?.moved == false && quiet?.isSaid == false)
let nowhere = [moves(from: nil)]
check(
  "on no element, as on an empty page",
  answer(nowhere, to: "Order")?.isNowhere == true && quiet?.isNowhere == false
    && answer(nowhere + [says("Pay"), comes("0x2")], to: "Pay")?.isNowhere == false
    && answer([line("ElementMovement decision: something new")], to: "Order")?.isNowhere == false)
check(
  "the same while the page says something by itself, also when Apple's call gives that",
  answer([moves(), says("Late", queued: true)], to: "Late").map { $0.words == "Order" && $0.after == ["Late"] && $0.moved == false } == true)
check(
  "where VoiceOver is: the new element, or the one that it stays on",
  quiet?.place == nil && quiet?.here?.id == "0x1" && quiet?.here?.label == "Order" && whole?.here == whole?.place)
check("but not with other words", answer([moves()], to: "Pay") == nil)
let alarm = answer([moves(), says("Your session ends"), says("Pay", "Button"), comes("0x2")], to: "Pay Button")
check("an alert between the move and its words", alarm?.words == "Pay Button" && alarm?.after == ["Your session ends"])
check("two moves since the call: the last one counts", answer([moves(), says("Pay"), comes("0x2"), moves(from: "0x2", at: 1.2), says("Help"), comes("0x3", "Help")], to: "Help")?.words == "Help")
check("the parts of a second count", answer([moves(at: 1.4), says("Pay"), comes("0x2")], to: "Pay", since: 1.5) == nil)
check("nothing without a move, or with one from before the call", answer([says("Pay")], to: "Pay") == nil && answer([moves(at: 0.9), says("Pay")], to: "Pay") == nil)
let late = answer([moves(at: 0.5), says("Order"), comes("0x1"), moves(), says("Pay"), comes("0x2")], to: "Pay")
check("late lines of the move before: not said by themselves", late?.words == "Pay" && late?.before == [])
check("silence: the log only says whether VoiceOver moved", answer([moves(), comes("0x2")], to: nil).map { $0.words == nil && $0.moved == true } == true)
check("what iOS keeps to itself is no text", answer([moves(), says("<private>"), comes("0x2")], to: "Pay") == nil)
let smile = String(repeating: "x", count: 63) + "\u{1F600}"
let half = String(decoding: Array(smile.utf16.prefix(64)), as: UTF16.self)
check("a text that Apple cut in the middle of an emoji", answer([moves(), says(smile), comes("0x2")], to: half)?.words == smile)
check("other spaces are the same words", answer([moves(), says("Pay ", "now"), comes("0x2")], to: "Pay\u{a0}now")?.words != nil)
check("no line of the log", VoiceLog.note(Data("Filtering the log data".utf8)) == nil && VoiceLog.note(line("Something else")) == nil)
let voicePath = FileManager.default.temporaryDirectory.appending(path: "talkover-\(getpid()).ndjson").path
func voice(_ lines: [Data]) { try! Data(lines.map { $0 + Data([10]) }.joined()).write(to: URL(fileURLWithPath: voicePath)) }
voice([moves(), says("Pay"), comes("0x2"), says("Later", queued: true)])
let voiceLog = VoiceLog(path: voicePath)
let read = voiceLog.answer(to: "Pay", since: noon)
check("from a file", read?.words == "Pay" && read?.after == ["Later"] && voiceLog.takeRest() == [])
voice([says("Shop", "Order"), says("Sale", queued: true)])
let landing = VoiceLog(path: voicePath)
check("the first words, whole, and nothing of before the first move comes later", landing.land(on: "Shop") == "Shop Order" && landing.takeRest() == [])
voice([says("Safari"), says("Sale", queued: true)])
let noMove = VoiceLog(path: voicePath)
check(
  "a text without a move that the line has already is not said by itself",
  noMove.answer(to: "Safari", since: noon) == nil && noMove.takeRest() == ["Sale"])
voice([says("Milk"), says("Milk"), moves(), says("Pay"), comes("0x2")])
let missedFirst = VoiceLog(path: voicePath)
let (lateStart, gone) = (noon.addingTimeInterval(5), noon)
_ = missedFirst.answer(to: "Milk", since: lateStart)
check("the text of a miss is taken out once, also before the next move", missedFirst.answer(to: "Pay", since: gone)?.before == ["Milk"])
/// Writes these lines after so many seconds, as the log does.
func add(_ data: Data, after seconds: Double) {
  DispatchQueue.global().asyncAfter(deadline: .now() + seconds) {
    let file = FileHandle(forWritingAtPath: voicePath)!
    file.seekToEndOfFile()
    file.write(data)
  }
}
voice([moves()])
let slow = VoiceLog(path: voicePath)
_ = slow.land(on: "Order")
add(moves(at: 1.1) + Data([10]), after: 0)
let stay = slow.answer(to: "Order", since: noon)
add(says("Pay") + Data([10]) + comes("0x2") + Data([10]) + says("Sale", queued: true) + Data([10]), after: 0)
Thread.sleep(forTimeInterval: 0.1)
check("words that come after a stay without words are not said by themselves", stay?.isSaid == false && slow.takeRest() == ["Sale"])
voice([moves()])
let late2 = VoiceLog(path: voicePath)
let wholeLine = says("Pay") + Data([10])
add(wholeLine.prefix(20), after: 0.2)
add(wholeLine.dropFirst(20) + comes("0x2") + Data([10]), after: 0.3)
let came = late2.answer(to: "Pay", since: noon)
check("lines that come late, in the middle of one: waits for them, and for the element", came?.words == "Pay" && came?.moved == true)
voice([moves(), comes("0x2")])
let afterSilence = VoiceLog(path: voicePath)
add(wholeLine, after: 0.2)
check("words that come after Apple's call gave none are the element's", afterSilence.answer(to: nil, since: noon)?.words == "Pay")
voice([moves()])
let twice = VoiceLog(path: voicePath)
let none = ["Milk", "Bread"].map { twice.answer(to: $0, since: noon) == nil }
add(says("Pay") + Data([10]) + comes("0x2") + Data([10]), after: 0)
let third = twice.answer(to: "Pay", since: noon)
let after = ["Milk", "Bread"].map { twice.answer(to: $0, since: noon) == nil }
check(
  "two misses, an answer, and two misses: still asked",
  none + after == [true, true, true, true] && third?.words == "Pay" && !FileManager.default.fileExists(atPath: voicePath + ".lost"))
voice([says("Basket"), says("Milk")])
let begun = Date()
let lost = VoiceLog(path: voicePath)
let missed = (0..<4).map { _ in lost.answer(to: "Pay", since: noon) == nil }
let took = Date().timeIntervalSince(begun)
check("lines that do not come: a second for each of three moves, then it is not asked any more", missed == [true, true, true, true] && took > 2.9 && took < 3.6)
check("and nothing counts as said by itself then", lost.takeRest() == [])
check("and run.sh can see that", FileManager.default.fileExists(atPath: voicePath + ".lost"))
try FileManager.default.removeItem(atPath: voicePath + ".lost")
/// The answers to moves with these lines, and whether the log was given up.
func answers(_ parts: [[Data]]) -> (found: [Bool], isLost: Bool) {
  let (found, isLost) = allAnswers(parts)
  return (found.map { $0 != nil }, isLost)
}
func allAnswers(_ parts: [[Data]]) -> (found: [VoiceLog.Answer?], isLost: Bool) {
  voice([])
  let log = VoiceLog(path: voicePath)
  let found = parts.map { part in
    let file = FileHandle(forWritingAtPath: voicePath)!
    file.seekToEndOfFile()
    file.write(part.reduce(Data()) { $0 + $1 + Data([10]) })
    return log.answer(to: "Pay", since: noon)
  }
  defer { try? FileManager.default.removeItem(atPath: voicePath + ".lost") }
  return (found, FileManager.default.fileExists(atPath: voicePath + ".lost"))
}
let pay = says("Pay")
check(
  "never a line with the new element, and the next move begins elsewhere: given up at that move",
  answers([[moves(), pay], [moves(), pay], [moves(from: "0x2"), pay], [moves(from: "0x3"), pay]]) == ([true, true, false, false], true))
check(
  "one such line in the walk is enough, and a move from no element says nothing",
  answers([[moves(), pay, comes("0x2")], [moves(from: "0x3"), pay]]) == ([true, true], false)
    && answers([[moves(), pay], [moves(from: nil), pay], [moves(), pay]]) == ([true, true, true], false))
let unplaced = allAnswers([[moves(), pay], [moves(), pay]]).found
check(
  "before such a line: the words, and not that VoiceOver is still at the element before",
  unplaced.allSatisfy { $0?.words == "Pay" && $0?.here == nil && $0?.moved == nil })
let nowhereTwice = allAnswers([[moves(from: nil), pay], [moves(from: nil), pay]]).found
check("but on an empty page, where VoiceOver is on no element, it stays there", nowhereTwice.last??.moved == false && nowhereTwice.last??.isNowhere == true)
try FileManager.default.removeItem(atPath: voicePath)

print("# The lines")
let file = FileManager.default.temporaryDirectory.appending(path: "talkover-\(getpid()).jsonl")
try Data().write(to: file)
let noRing: Ring? = nil
try JSONLines(path: file.path).write([
  ("type", "step"), ("ring", Ring(x: 16, y: 170.666, width: 96, height: 0.5)), ("none", noRing),
  ("rings", [ring(button)]), ("text", "a\u{2028}b\u{2029}c"),
  ("notReached", NotReached(before: [], after: [element(nil, "Save", button)])),
])
check(
  "schemaVersion 1 after type; an object keeps its order and has two decimals, also in a list; no line separators",
  try String(contentsOf: file, encoding: .utf8)
    == #"{"type":"step","schemaVersion":1,"ring":{"x":16,"y":170.67,"width":96,"height":0.5},"none":null,"#
    + #""rings":[{"x":40,"y":50,"width":100,"height":44}],"text":"a\u2028b\u2029c","#
    + #""notReached":{"before":[],"after":[{"type":null,"label":"Save","identifier":"id","#
    + #""frame":{"x":40,"y":50,"width":100,"height":44}}]}}"# + "\n")
try FileManager.default.removeItem(at: file)

exit(failed ? 1 : 0)
