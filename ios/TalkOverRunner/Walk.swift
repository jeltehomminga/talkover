// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// Walks the screen that is showing with VoiceOver, from the first element to the last, and writes a line for every step.
///
/// Apple's service returns only what VoiceOver says. It does not say which element that is, or whether VoiceOver moved
/// at all. The ring that VoiceOver draws around its element shows where it is, and so whether it moved. Where the ring
/// cannot tell, the same text again means: did not move. That is wrong for neighbours that sound the same, and
/// therefore every repeat on the way forward is written down.
@MainActor
struct Walk {
  private struct Move {
    /// `nil` when VoiceOver said nothing.
    let text: String?
    let seconds: Double
    /// `nil` when the screen does not show it.
    var moved: Bool?
    var ring: Ring?
  }

  /// What the `end` line tells about the walk.
  private struct Trail {
    var steps = 0
    /// Nil as long as the walk has not come to its end.
    var reason: String?
    /// The app before VoiceOver was on.
    var app: TreeElement?
    var statusBar = 0.0
    private(set) var first, last: Ring?
    /// From the first element on.
    private var rings: [Ring] = []
    private var heard: [String] = []

    mutating func start(_ move: Move) {
      (first, rings, heard) = (move.ring, [], [])
      add(move)
    }

    mutating func add(_ move: Move) {
      last = move.ring
      if let ring = move.ring { rings.append(ring) }
      if let text = move.text { heard.append(text) }
    }

    func missed(_ end: NotReached.End, in app: TreeElement?) -> [TreeElement] {
      app.map { NotReached.elements(end, end == .before ? first : last, in: $0, statusBar: statusBar, rings: rings, heard: heard) } ?? []
    }
  }

  private let run: Run
  private let maxRepeats: Int
  private let maxSilent: Int
  private let maxMoves: Int
  /// Seconds to wait after each line, so that VoiceOver can finish speaking.
  private let pause: Double
  /// The folder that keeps the screenshots, or nil.
  private let pictures: String?

  init(_ parameters: Parameters) throws {
    run = try Run("walk", parameters)
    maxRepeats = try parameters.number("MAX_REPEATS")
    maxSilent = try parameters.number("MAX_SILENT")
    maxMoves = try parameters.number("MAX_MOVES")
    pause = try parameters.seconds("PAUSE")
    pictures = (try? parameters.text("PICTURES")).flatMap { $0.isEmpty ? nil : $0 }
  }

  func callAsFunction() throws {
    var trail = Trail()
    try run {
      let reason = try walk(&trail)
      trail.reason = reason
      return reason
    } results: {
      var results: [(String, any Encodable)] = [("steps", trail.steps)]
      // When VoiceOver did not go off, the end line is an error.
      if let reason = trail.reason, !run.voiceOver.isEnabled,
        let notReached = NotReached(
          before: trail.missed(.before, in: trail.app),
          after: reason == "limit" ? [] : trail.missed(.after, in: tree()))
      {
        results.append(("notReached", notReached))
      }
      return results
    }
  }

  /// Nil when Apple cannot give it: a walk goes on without.
  private func tree() -> TreeElement? { (try? run.app.snapshot()).map(TreeElement.init) }

  private func walk(_ trail: inout Trail) throws -> String {
    let name = run.app.label

    try run.turnOff()
    trail.app = tree()
    let screen = try Screen(pictures: pictures)
    trail.statusBar = screen.statusBar
    try run.check()
    try run.voiceOver.enable()

    let first = try moveToFirst(appName: name, on: screen, &trail)
    var index = 1
    trail.steps = 1
    try write(first, on: screen, index: index)
    try pauseAfterLine()
    var standstill = Standstill(heard: first.text)
    var place = first.ring
    for _ in 0..<maxMoves {
      var move = try next(run.voiceOver.moveForward, after: standstill, on: screen)
      // On a busy machine VoiceOver's ring can come seconds after its words. If something else changed too, a list can
      // also have scrolled by exactly one row: then only after a slow move. One mostly takes 0.5 to 1 second.
      let limit = Date(timeIntervalSinceNow: 5)
      while move.ring != nil, move.ring == place, move.text != standstill.heard,
        move.moved == false || move.seconds > 1.5, Date() < limit
      {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        try run.check()
        (move.moved, move.ring) = try screen.look(sameWords: false, again: true)
      }
      place = move.ring
      trail.add(move)
      standstill.add(move.text, moved: move.moved)
      if move.moved == false {
        try write(move, on: screen)
      } else {
        index += 1
        if standstill.repeats == 0 { trail.steps += 1 }
        try write(move, on: screen, index: index, repeats: standstill.repeats)
      }
      try pauseAfterLine()
      if let reason = standstill.end(maxRepeats: maxRepeats, maxSilent: maxSilent) { return reason }
    }
    return "limit"
  }

  /// VoiceOver mostly starts on the first element, but an app or iOS can put it elsewhere. So go back until it stands
  /// still, by the same rules as at the end. The first text has the app's name in it, "selected MyApp Home Button"; the
  /// moves back give the plain text. When the tree still has elements above, moves were perhaps lost: then it tries again.
  private func moveToFirst(appName: String, on screen: Screen, _ trail: inout Trail) throws -> Move {
    let limit = 200
    var tries = 3
    let landing = try move(firstSpeech, on: screen).text?.replacingOccurrences(of: "\(appName) ", with: "")
    var standstill = Standstill(heard: landing)
    for _ in 0..<limit {
      let move = try next(run.voiceOver.moveBackward, after: standstill, on: screen)
      standstill.add(move.text, moved: move.moved)
      guard standstill.end(maxRepeats: maxRepeats, maxSilent: maxSilent) != nil else { continue }
      trail.start(move)
      tries -= 1
      if tries == 0 || trail.missed(.before, in: trail.app).isEmpty { return move }
      standstill = Standstill(heard: move.text)
    }
    throw Failure("VoiceOver did not reach the first element in \(limit) moves.")
  }

  /// On a new simulator VoiceOver can take minutes to load. Until then it says nothing, and a move fails.
  private func firstSpeech() throws -> XCUIVoiceOverService.Output {
    do { return try run.voiceOver.currentSpeech() } catch XCUIVoiceOverService.Error.noSpeech {}
    let limit = Date(timeIntervalSinceNow: 300)
    while true {
      do {
        return try run.voiceOver.moveBackward()
      } catch where Date() < limit {
        if case XCUIVoiceOverService.Error.noSpeech = error { throw error }
        try run.check()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
      }
    }
  }

  /// In tenths of a second, so that a stop still ends the walk at once. Not part of a line's `seconds`.
  private func pauseAfterLine() throws {
    let end = Date(timeIntervalSinceNow: pause)
    while Date() < end {
      try run.check()
      RunLoop.current.run(until: min(end, Date(timeIntervalSinceNow: 0.1)))
    }
  }

  private func next(
    _ direction: () throws -> XCUIVoiceOverService.Output, after standstill: Standstill, on screen: Screen
  ) throws -> Move {
    // VoiceOver sometimes loses a move. Give it a moment before the next try.
    if standstill.stays > 0 || standstill.repeats > 0 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5)) }
    try run.check()
    try run.checkFront()
    var move = try move(direction, on: screen, heard: standstill.heard)
    move.moved = standstill.checked(move.moved, text: move.text, ring: move.ring)
    return move
  }

  private func move(
    _ call: () throws -> XCUIVoiceOverService.Output, on screen: Screen, heard: String? = nil
  ) throws -> Move {
    let start = ContinuousClock.now
    var text: String?
    do {
      text = try call().utterance
    } catch XCUIVoiceOverService.Error.noSpeech {
      text = nil
    }
    let seconds = (ContinuousClock.now - start) / .seconds(1)
    let (moved, ring) = try screen.look(sameWords: text != nil && text == heard)
    return Move(text: text, seconds: seconds, moved: moved, ring: ring)
  }

  /// Without an index it is a move that stayed.
  private func write(_ move: Move, on screen: Screen, index: Int? = nil, repeats: Int = 0) throws {
    var fields: [(String, any Encodable)] = [("type", index == nil ? "stay" : "step")]
    if let index { fields.append(("index", index)) }
    fields.append(("utterance", move.text))
    if let text = move.text {
      fields.append(("possiblyTruncated", text.utf16.count == 64))
    } else {
      fields.append(("error", "noSpeech"))
    }
    if repeats > 0 { fields.append(("repeat", repeats)) }
    fields.append(("moved", move.moved))
    fields.append(("ring", move.ring))
    fields.append(("seconds", (move.seconds * 100).rounded() / 100))
    if let name = try screen.keepLast() { fields.append(("picture", name)) }
    try run.output.write(fields)
  }
}
