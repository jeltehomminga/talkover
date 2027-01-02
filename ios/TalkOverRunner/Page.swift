// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import CoreGraphics

/// The web page that Safari shows, and Safari's own controls around it, from one tree.
struct Page {
  static let browser = "com.apple.mobilesafari"

  /// What the site sent, without anything of Safari.
  let root: TreeElement
  /// What has a label outside of the page: Back, Page Menu, Address, refresh, Tabs and the scroll bars.
  private let controls: [TreeElement]
  private let labels: Set<String>
  /// Whether nothing on the page has a label. Safari's start page has such an empty one below its own buttons.
  var isEmpty: Bool { labels.allSatisfy(\.isEmpty) }

  /// Nil when Safari shows no page, such as its start page.
  init?(in app: TreeElement) {
    var (page, controls): (TreeElement?, [TreeElement]) = (nil, [])
    func visit(_ element: TreeElement, depth: Int) {
      let isWeb = element.type == "webView"
      // Safari has three of them in each other, with the scroll bars in the second. More of them are frames of the page.
      if isWeb, depth == 2 || !element.children.contains(where: \.hasWebView) {
        if page == nil { page = element }
        return
      }
      if !element.label.squeezed.isEmpty, element.type != "application" { controls.append(element) }
      for child in element.children { visit(child, depth: isWeb ? depth + 1 : depth) }
    }
    visit(app, depth: 0)
    guard let page else { return nil }
    (root, self.controls, labels) = (page, controls, Set(page.labels))
  }

  /// Whether VoiceOver is on one of Safari's controls, and nil when this tree is too old to tell: the words are a
  /// control's, and the place is not. Safari's bar can have moved, or the page got something with the same words. Without a
  /// place from VoiceOver's log only the words count, and then a control with the words of something on the page counts as
  /// the page's.
  func isControl(_ text: String?, _ place: VoiceLog.Place?, isNew: Bool = false) -> Bool? {
    guard let place else {
      guard let text = text?.squeezed else { return false }
      let longest = { (labels: [String]) in labels.filter { !$0.isEmpty && text.hasPrefix($0) }.map(\.count).max() ?? 0 }
      return longest(controls.map(\.name)) > longest(Array(labels))
    }
    let label = place.label.squeezed
    let same = controls.filter { $0.label.squeezed == label || $0.isBar && $0.name == Self.name(ofBar: label) }
    if same.isEmpty { return false }
    if same.contains(where: { $0.frame?.isNear(place.frame) == true }) { return true }
    return isNew ? !labels.contains(label) : nil
  }

  /// A scroll bar says after its name how many pages there are, and that changes.
  fileprivate static func name(ofBar label: String) -> String { String(label.prefix { $0 != "," }) }
}

extension CGRect {
  /// VoiceOver's log and Apple's tree round differently.
  fileprivate func isNear(_ other: CGRect) -> Bool {
    [minX - other.minX, minY - other.minY, width - other.width, height - other.height].allSatisfy { abs($0) <= 2 }
  }
}

extension TreeElement {
  fileprivate var hasWebView: Bool { type == "webView" || children.contains(where: \.hasWebView) }
  fileprivate var labels: [String] { [label.squeezed] + children.flatMap(\.labels) }
  fileprivate var isBar: Bool { type == "other" }
  fileprivate var name: String { isBar ? Page.name(ofBar: label.squeezed) : label.squeezed }
}
