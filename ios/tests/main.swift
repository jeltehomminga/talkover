// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Checks Ring.swift, Standstill.swift and NotReached.swift on the Mac; test-run.sh builds and starts this.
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
func look(_ drawings: [Drawing], after previous: Sight, sameWords: Bool = false) -> Sight {
  Sight(picture(drawings), after: previous, sameWords: sameWords)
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
