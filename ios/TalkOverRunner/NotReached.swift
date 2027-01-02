// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation

/// An element of the app's accessibility tree, with what tells whether VoiceOver was on it.
struct TreeElement: JSONObject {
  let type: String?
  let label, identifier: String
  let frame: CGRect?
  let children: [TreeElement]

  var fields: [(String, any Encodable)] {
    [("type", type), ("label", label), ("identifier", identifier), ("frame", frame)]
  }

  /// The same kind, label and place, here or further down.
  func has(_ other: TreeElement) -> Bool {
    type == other.type && label == other.label && frame == other.frame || children.contains { $0.has(other) }
  }
}

/// The elements above the first stop of a walk and below its last one that VoiceOver was not on. A false alarm is worse
/// than a miss, so in doubt an element is left out.
struct NotReached: JSONObject {
  enum End { case before, after }

  private static let stops = names(
    """
    button radioButton checkBox disclosureTriangle popUpButton comboBox menuButton toolbarButton slider \
    segmentedControl pickerWheel switch toggle link searchField staticText textField secureTextField textView menuItem \
    stepper tab
    """)
  /// VoiceOver goes into these, also when they have a label.
  private static let containers = names(
    "application window navigationBar toolbar tabBar table collectionView scrollView webView alert sheet")
  /// What sticks out of these cannot be seen, but the tree has it.
  private static let scrolling = names("table collectionView scrollView webView")
  private static let ignored = names("keyboard statusBar scrollBar")

  let before, after: [TreeElement]

  var fields: [(String, any Encodable)] { [("before", before), ("after", after)] }

  init?(before: [TreeElement], after: [TreeElement]) {
    if before.isEmpty && after.isEmpty { return nil }
    (self.before, self.after) = (before, after)
  }

  /// `ring` is that of the first stop for `.before` and of the last one for `.after`; `rings` and `heard` are of all.
  /// `statusBar` is its height: a list can scroll its rows behind it. A web view can begin below it.
  static func elements(
    _ end: End, _ ring: Ring?, in root: TreeElement, statusBar: Double, rings: [Ring], heard: [String]
  ) -> [TreeElement] {
    guard let ring, let screen = root.frame else { return [] }
    let visible = screen.divided(atDistance: statusBar - screen.minY, from: .minYEdge).remainder
    return candidates(in: root, visible: visible, onPage: root.type == "webView").filter { element in
      guard let frame = element.frame else { return false }
      // Frames and rings are rounded differently.
      let isBeyond = end == .before ? frame.maxY <= ring.y + 1 : frame.minY >= ring.y + ring.height - 1
      let center = CGPoint(x: frame.midX, y: frame.midY)
      return isBeyond
        && !rings.contains { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height).contains(center) }
        && !heard.contains { isHeard(element.label, in: $0) }
    }
  }

  private static func candidates(in element: TreeElement, visible: CGRect, onPage: Bool) -> [TreeElement] {
    let type = element.type ?? ""
    let isBlank = element.label.allSatisfy(\.isWhitespace)
    if ignored.contains(type) { return [] }
    if stops.contains(type) {
      return !isBlank && element.frame.map { !$0.isEmpty && visible.contains($0) } == true ? [element] : []
    }
    // VoiceOver takes these as one element. On a web page the page itself has its title, and its parts have names.
    if type == "cell" || !isBlank && !containers.contains(type) && !(onPage && type == "other") { return [] }
    let inside = scrolling.contains(type) ? visible.intersection(element.frame ?? visible) : visible
    return element.children.flatMap { candidates(in: $0, visible: inside, onPage: onPage) }
  }

  private static func isHeard(_ label: String, in utterance: String) -> Bool {
    // VoiceOver can put a space before a comma. A label without any letter or digit counts as it is.
    let letters = words(label)
    guard !letters.isEmpty else { return utterance.contains(label) }
    let (label, text) = (letters.joined(separator: " "), words(utterance).joined(separator: " "))
    if text.contains(label) { return true }
    // VoiceOver's text stops at 64, so the label can begin at any word and be cut off.
    guard utterance.utf16.count == 64 else { return false }
    let heard = words(utterance)
    return heard.indices.contains { label.hasPrefix(heard[$0...].joined(separator: " ")) }
  }

  private static func words(_ text: String) -> [Substring] {
    text.lowercased().split { !$0.isLetter && !$0.isNumber }
  }

  private static func names(_ text: String) -> Set<String> { Set(text.components(separatedBy: " ")) }
}

/// The stops of a walk, and what they leave out of the app's tree.
struct Trail {
  /// The app before VoiceOver was on, or the web page before VoiceOver went forward in it.
  var before: TreeElement?
  /// The height of the status bar.
  var statusBar = 0.0
  private var first, last: Ring?
  private var rings: [Ring] = []
  private var heard: [String] = []

  mutating func start(_ text: String?, ring: Ring?) {
    (first, rings, heard) = (ring, [], [])
    add(text, ring: ring)
  }

  mutating func add(_ text: String?, ring: Ring?) {
    last = ring
    if let ring { rings.append(ring) }
    if let text { heard.append(text) }
  }

  /// Whether the tree has something above the first stop.
  var seemsLate: Bool { before.map { !missed(.before, first, in: $0).isEmpty } ?? false }

  /// `after` is the app when VoiceOver is off again.
  func notReached(_ reason: String, in after: TreeElement) -> NotReached? {
    NotReached(
      // What went away or scrolled in the meantime could not be reached there.
      before: before.map { missed(.before, first, in: $0).filter(after.has) } ?? [],
      after: reason == "limit" ? [] : missed(.after, last, in: after))
  }

  private func missed(_ end: NotReached.End, _ ring: Ring?, in root: TreeElement) -> [TreeElement] {
    NotReached.elements(end, ring, in: root, statusBar: statusBar, rings: rings, heard: heard)
  }
}
