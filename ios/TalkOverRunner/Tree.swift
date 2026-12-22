// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// Writes the accessibility tree of the app as XCUITest sees it, from one snapshot, as raw as Apple gives it.
@MainActor
struct Tree {
  private let run: Run

  init(_ parameters: Parameters) throws {
    run = try Run("dump", parameters)
  }

  func callAsFunction() throws {
    var elements = 0
    var seconds: Double?
    try run {
      try run.check()
      let start = ContinuousClock.now
      let root = Node(try run.app.snapshot())
      seconds = ((ContinuousClock.now - start) / .seconds(1) * 100).rounded() / 100
      elements = root.count
      try run.output.write([("type", "tree"), ("root", root)])
      return "done"
    } results: {
      [("elements", elements), ("seconds", seconds)]
    }
  }
}

struct Node: JSONObject {
  private let type: String?
  private let identifier, label, title: String
  private let value, placeholder: String?
  private let frame: CGRect?
  private let enabled, selected, hasFocus: Bool
  private let children: [Node]

  @MainActor
  init(_ snapshot: any XCUIElementSnapshot) {
    type = Element.name(of: snapshot.elementType)
    identifier = snapshot.identifier
    label = snapshot.label
    title = snapshot.title
    value = snapshot.value.map { $0 as? String ?? "\($0)" }
    placeholder = snapshot.placeholderValue
    frame = Element.frame(snapshot.frame)
    enabled = snapshot.isEnabled
    selected = snapshot.isSelected
    hasFocus = snapshot.hasFocus
    children = snapshot.children.map(Node.init)
  }

  var count: Int { children.reduce(1) { $0 + $1.count } }

  var fields: [(String, any Encodable)] {
    [
      ("type", type), ("identifier", identifier), ("label", label), ("value", value), ("placeholder", placeholder),
      ("title", title), ("frame", frame), ("enabled", enabled), ("selected", selected), ("hasFocus", hasFocus),
      ("children", children),
    ]
  }
}

extension TreeElement {
  @MainActor
  init(_ snapshot: any XCUIElementSnapshot) {
    self.init(
      type: Element.name(of: snapshot.elementType), label: snapshot.label, identifier: snapshot.identifier,
      frame: Element.frame(snapshot.frame), children: snapshot.children.map(TreeElement.init))
  }
}
