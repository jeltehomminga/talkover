// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// What the sources of a walk use of XCTest and UIKit, with a small screen and a VoiceOver of our own behind it.
import CoreGraphics
import Foundation
import ImageIO

/// An app or a page in Safari, one element below the other, and where VoiceOver, its ring and its log are.
@MainActor
final class World {
  static var now: World!

  let isPage: Bool
  /// On this many pictures after VoiceOver came to an element, the first time, its ring is still at the one before.
  var late: [Int: Int] = [:]
  /// VoiceOver draws its ring before the page scrolls, and leaves it there.
  var ringStaysOld = false
  /// On its first so many pictures each shows a little more, as of a page that is still loading.
  var loading = 0
  /// The first and the last element are made anew at each move that stays: VoiceOver comes to another one at the same place.
  var remakesEnds = false
  /// Safari's alert, which comes over the page after this many moves. VoiceOver goes through it, and on to Safari's bar.
  var alert: (words: [String], after: Int)?
  /// The page is gone from then on, and nothing says what is over it.
  var alertHasNoWords = false
  /// VoiceOver does not get out of it.
  var alertHolds = false
  /// How many of the next trees after the walk went through the page cannot be read, and how many have an empty page.
  var (unreadable, empty) = (0, 0)
  var unreadableAtFirst = 0
  /// Each tree takes so many seconds, and has the page without its elements, as Apple gives a very large one.
  var hugeTree = 0.0
  var hasLog = true
  /// Each move takes so many seconds.
  var slow = 0.0
  private(set) var moves = 0
  private(set) var pictures = 0

  private let size = CGSize(width: 160, height: 240)
  /// The elements that scroll are between the status bar and Safari's bar.
  private let top = 20.0, bottom = 200.0
  private let elements: [(label: String, frame: CGRect)]
  private let rows: Int
  private var scrolled = 0.0
  private var focus: Int
  private var alertFocus: Int?
  private var ring, drawnRing: CGRect?
  private var picturesToWait = 0
  private let log: FileHandle
  fileprivate var isOn = false
  fileprivate var said = ""

  /// VoiceOver starts at the element with the number `start`. From one element to the next it is `pitch` points.
  init(_ labels: [String], isPage: Bool, start: Int, pitch: Double, log path: String) {
    (self.isPage, rows, focus) = (isPage, labels.count, start)
    let bar = isPage ? ["Back", "Address", "Tabs"] : []
    elements =
      labels.enumerated().map { ($1, CGRect(x: 20, y: 24 + Double($0) * pitch, width: 120, height: 20)) }
      + bar.enumerated().map { ($1, CGRect(x: 10 + Double($0) * 50, y: 210, width: 40, height: 20)) }
    log = FileHandle(forWritingAtPath: path)!
  }

  func tree() throws -> Snapshot {
    Thread.sleep(forTimeInterval: hugeTree)
    if focus < rows, unreadableAtFirst > 0 {
      unreadableAtFirst -= 1
      throw XCTSkip("no tree")
    }
    let isEmpty = focus >= rows && empty > 0
    if focus >= rows, unreadable > 0 {
      unreadable -= 1
      throw XCTSkip("no tree")
    }
    if isEmpty { empty -= 1 }
    let all = elements.indices.map { Snapshot(elementType: "button", label: elements[$0].label, frame: frame($0)) }
    let screen = CGRect(origin: .zero, size: size)
    var content = Array(all[..<rows])
    if isPage {
      if isCovered || isEmpty || hugeTree > 0 { content = [Snapshot(elementType: nil, frame: .zero)] }
      for _ in 1...3 { content = [Snapshot(elementType: "webView", frame: screen, children: content)] }
    }
    if let alert, isCovered, !alertHasNoWords {
      let words = alert.words.indices.map {
        Snapshot(elementType: $0 == 0 ? "textView" : "button", label: alert.words[$0], frame: alertFrame($0))
      }
      let dialog = Snapshot(elementType: "other", identifier: "SFDialogView", frame: screen, children: words)
      content = [Snapshot(elementType: "webView", frame: screen, children: [dialog])]
    }
    return Snapshot(elementType: "application", label: app, frame: screen, children: content + all[rows...])
  }

  private var isCovered: Bool { alert.map { moves >= $0.after } ?? false }
  fileprivate var app: String { isPage ? "Safari" : "App" }
  var bundleId: String { isPage ? Page.browser : "com.example.app" }

  fileprivate func turnOn() {
    isOn = true
    if moveInAlert(0) { return }
    say("\(app) \(elements[focus].label) Button")
    (ring, drawnRing) = (frame(focus), frame(focus))
  }

  fileprivate func move(_ step: Int) {
    Thread.sleep(forTimeInterval: slow)
    if moveInAlert(step) { return moves += 1 }
    moves += 1
    write("ElementMovement decision: current=\(place(focus))")
    let next = focus + step
    guard elements.indices.contains(next) else {
      if remakesEnds {
        say("\(elements[focus].label) Button")
        write("Will set element: \(place(elements[focus].label, frame(focus), id: 0x100 + moves))")
      }
      return
    }
    focus = next
    say("\(elements[focus].label) Button")
    write("Will set element: \(place(focus))")
    ring = frame(focus)
    if focus < rows, ring!.minY < top || ring!.maxY > bottom {
      let end = elements[rows - 1].frame.maxY + 4 - bottom
      scrolled = min(max(0, elements[focus].frame.midY - (top + bottom) / 2), end)
      if !ringStaysOld { ring = frame(focus) }
    }
    picturesToWait = late.removeValue(forKey: focus) ?? 0
  }

  private func moveInAlert(_ step: Int) -> Bool {
    guard let alert, isCovered, focus < rows else { return false }
    let old = alertFocus.map { place(alert.words[$0], alertFrame($0), id: 0x90 + $0) } ?? place(focus)
    write("ElementMovement decision: current=\(old)")
    let next = alertFocus.map { max($0 + step, 0) } ?? 0
    if next == alert.words.count, alertHolds { return true }
    if next == alert.words.count {
      (focus, alertFocus) = (rows, nil)
      say("\(elements[focus].label) Button")
      write("Will set element: \(place(focus))")
      ring = frame(focus)
      return true
    }
    guard next != alertFocus else { return true }
    alertFocus = next
    say(alert.words[next] + (next == 0 ? "" : " Button"))
    write("Will set element: \(place(alert.words[next], alertFrame(next), id: 0x90 + next))")
    ring = alertFrame(next)
    return true
  }

  private func alertFrame(_ index: Int) -> CGRect { CGRect(x: 30, y: 70 + Double(index) * 40, width: 100, height: 30) }

  private func frame(_ index: Int) -> CGRect {
    elements[index].frame.offsetBy(dx: 0, dy: index < rows ? -scrolled : 0)
  }

  private func say(_ words: String) {
    said = words
    write("SEND req:[0x1] OutputRequest:\nAction: '\(words)'")
  }

  private func place(_ index: Int) -> String { place(elements[index].label, frame(index), id: index + 1) }

  private func place(_ label: String, _ frame: CGRect, id: Int) -> String {
    "VOTElement 0x1 { <AXUIElement: 0x\(String(id, radix: 16))> } \(label) "
      + "{{\(frame.minX), \(frame.minY)}, {\(frame.width), \(frame.height)}} \(bundleId)"
  }

  private func write(_ message: String) {
    guard hasLog else { return }
    let time = DateFormatter()
    time.locale = Locale(identifier: "en_US_POSIX")
    time.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSZ"
    // A millisecond later: the format cuts the rest off, and a line from before the move does not count.
    let fields = ["eventMessage": message, "timestamp": time.string(from: Date(timeIntervalSinceNow: 0.001))]
    log.write(try! JSONEncoder().encode(fields) + Data([10]))
  }

  fileprivate func draw() -> CGImage {
    pictures += 1
    if picturesToWait > 0 { picturesToWait -= 1 } else { drawnRing = ring }
    let context = CGContext(
      data: nil, width: Int(size.width) * 3, height: Int(size.height) * 3, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.translateBy(x: 0, y: size.height * 3)
    context.scaleBy(x: 3, y: -3)
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill([CGRect(origin: .zero, size: size)])
    context.setFillColor(CGColor(gray: 0.5, alpha: 1))
    for index in elements.indices {
      // A bar for the text, as wide as its letters say: the same words look the same.
      let width = elements[index].label.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 30 + 4
      context.fill([CGRect(x: frame(index).minX + 6, y: frame(index).minY + 7, width: Double(width), height: 6)])
    }
    if isCovered { context.fill([CGRect(x: 15, y: 60, width: 130, height: 120)]) }
    context.fill([CGRect(x: 149, y: 30, width: min(pictures, loading), height: 10)])
    if isOn, let drawnRing {
      context.setLineWidth(2)
      context.addPath(CGPath(roundedRect: drawnRing, cornerWidth: 8, cornerHeight: 8, transform: nil))
      context.strokePath()
    }
    return context.makeImage()!
  }
}

@MainActor
final class XCUIVoiceOverService {
  struct Output { let utterance: String }
  enum Error: Swift.Error { case noSpeech }

  var isEnabled: Bool { World.now.isOn }
  func enable() throws { World.now.turnOn() }
  func disable() throws { World.now.isOn = false }
  func currentSpeech() throws -> Output { Output(utterance: World.now.said) }
  func moveForward() throws -> Output { try move(1) }
  func moveBackward() throws -> Output { try move(-1) }

  private func move(_ step: Int) throws -> Output {
    World.now.move(step)
    return try currentSpeech()
  }
}

@MainActor
final class XCUIDevice {
  enum Appearance { case light, dark }
  static let shared = XCUIDevice()
  let voiceOverService = XCUIVoiceOverService()
  let appearance = Appearance.light
}

@MainActor
final class UIDevice {
  static let current = UIDevice()
  let systemVersion = "27.2"
}

@MainActor
final class XCUIApplication {
  enum State { case runningForeground, runningBackground, runningBackgroundSuspended }
  struct StatusBars { let firstMatch = (exists: true, frame: CGRect(x: 0, y: 0, width: 160, height: 20)) }
  let state = State.runningForeground
  let statusBars = StatusBars()

  init(bundleIdentifier: String) {}
  var label: String { World.now.app }
  func activate() {}
  func wait(for state: State, timeout: Double) -> Bool { true }
  func snapshot() throws -> any XCUIElementSnapshot { try World.now.tree() }
}

protocol XCUIElementSnapshot {
  var elementType: String? { get }
  var label: String { get }
  var identifier: String { get }
  var frame: CGRect { get }
  var children: [any XCUIElementSnapshot] { get }
}

extension XCUIElementSnapshot {
  var title: String { "" }
  var value: Any? { nil }
  var placeholderValue: String? { nil }
  var isEnabled: Bool { true }
  var isSelected: Bool { false }
  var hasFocus: Bool { false }
}

struct Snapshot: XCUIElementSnapshot {
  let elementType: String?
  var label = ""
  var identifier = ""
  let frame: CGRect
  var children: [any XCUIElementSnapshot] = []
}

/// In the runner it is in Audit.swift, which is not part of a walk.
enum Element {
  static func name(of type: String?) -> String? { type }
  static func frame(_ frame: CGRect) -> CGRect? { frame }
}

struct XCUIScreenshot {
  let image: (imageOrientation: CGImagePropertyOrientation, scale: Double, cgImage: CGImage?)
  let pngRepresentation = Data()
}

@MainActor
final class XCUIScreen {
  static let main = XCUIScreen()
  func screenshot() -> XCUIScreenshot { XCUIScreenshot(image: (.up, 3, World.now.draw())) }
}

struct XCTSkip: Error { init(_ message: String) {} }
