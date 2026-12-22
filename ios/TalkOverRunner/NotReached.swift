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
  /// `statusBar` is its height: a list can scroll its rows behind it.
  static func elements(
    _ end: End, _ ring: Ring?, in root: TreeElement, statusBar: Double, rings: [Ring], heard: [String]
  ) -> [TreeElement] {
    guard let ring, let screen = root.frame else { return [] }
    let visible = CGRect(x: screen.minX, y: statusBar, width: screen.width, height: screen.maxY - statusBar)
    return candidates(in: root, visible: visible).filter { element in
      guard let frame = element.frame else { return false }
      // Frames and rings are rounded differently.
      let isBeyond = end == .before ? frame.maxY <= ring.y + 1 : frame.minY >= ring.y + ring.height - 1
      let center = CGPoint(x: frame.midX, y: frame.midY)
      return isBeyond
        && !rings.contains { CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height).contains(center) }
        && !heard.contains { isHeard(plain(element.label), in: $0) }
    }
  }

  private static func candidates(in element: TreeElement, visible: CGRect) -> [TreeElement] {
    let type = element.type ?? ""
    let isBlank = plain(element.label).isEmpty
    if ignored.contains(type) { return [] }
    if stops.contains(type) {
      return !isBlank && element.frame.map { !$0.isEmpty && visible.contains($0) } == true ? [element] : []
    }
    // VoiceOver takes these as one element.
    if type == "cell" || !isBlank && !containers.contains(type) { return [] }
    let inside = scrolling.contains(type) ? visible.intersection(element.frame ?? visible) : visible
    return element.children.flatMap { candidates(in: $0, visible: inside) }
  }

  private static func isHeard(_ label: String, in utterance: String) -> Bool {
    let text = plain(utterance)
    if text.contains(label) { return true }
    // VoiceOver's text stops at 64, so the label can begin at any word and be cut off.
    guard utterance.utf16.count == 64 else { return false }
    let words = text.split(separator: " ")
    return words.indices.contains { label.hasPrefix(words[$0...].joined(separator: " ")) }
  }

  private static func plain(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
  }

  private static func names(_ text: String) -> Set<String> { Set(text.components(separatedBy: " ")) }
}
