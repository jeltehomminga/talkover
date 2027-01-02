// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// Walks the screen that is showing with VoiceOver, from the first element to the last, and writes a line for every step.
///
/// Apple's service returns only what VoiceOver says. It does not say which element that is, or whether VoiceOver moved
/// at all. The ring that VoiceOver draws around its element shows where it is, and so whether it moved. Where the ring
/// cannot tell, VoiceOver's own log does. Without that log, the same text again means: did not move. That is wrong for
/// neighbours that sound the same, and therefore every repeat on the way forward is written down.
@MainActor
struct Walk {
  private struct Move {
    /// `nil` when VoiceOver said nothing.
    var text: String?
    let seconds: Double
    /// `nil` when the screen does not show it.
    var moved: Bool?
    var ring: Ring?
    /// Where the ring was in the picture, also when `ring` leaves it out because it is not sure.
    var drawn: Ring?
    /// What VoiceOver's log says about this move. Then `text` is whole.
    var logged: VoiceLog.Answer?

    var isElsewhere: Bool { logged?.isElsewhere == true }
    /// Two elements can have the same place. Then the ring is right, although it stayed.
    var isInPlace: Bool {
      guard isElsewhere, let ring, let frame = logged?.place?.frame else { return false }
      return frame.isNear(CGRect(x: ring.x, y: ring.y, width: ring.width, height: ring.height))
    }

    /// A ring that is still at the element before comes late, and tells nothing, when the log names another element.
    mutating func believeLog() {
      if moved == false, isElsewhere { (moved, ring) = (true, isInPlace ? ring : nil) }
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
  private let log: VoiceLog
  private let isBrowser: Bool
  /// The web page, when Safari shows one.
  private var page: Page?

  init(_ parameters: Parameters) throws {
    run = try Run("walk", parameters)
    maxRepeats = try parameters.number("MAX_REPEATS")
    maxSilent = try parameters.number("MAX_SILENT")
    maxMoves = try parameters.number("MAX_MOVES")
    pause = try parameters.seconds("PAUSE")
    pictures = (try? parameters.text("PICTURES")).flatMap { $0.isEmpty ? nil : $0 }
    log = VoiceLog(path: try parameters.text("VOICE_LOG"))
    isBrowser = run.bundleId == Page.browser
  }

  mutating func callAsFunction() throws {
    var steps = 0
    var trail = Trail()
    var end: String?
    try run {
      let reason = try walk(steps: &steps, &trail)
      end = reason
      return reason
    } results: {
      // Not after an error, and VoiceOver that did not go off is one.
      guard let end, !run.voiceOver.isEnabled, let app = tree(),
        let notReached = trail.notReached(end, in: page == nil ? app : Page(in: app)?.root ?? app)
      else {
        return [("steps", steps)]
      }
      return [("steps", steps), ("notReached", notReached)]
    }
  }

  /// Nil when Apple cannot give it: a walk goes on without.
  private func tree() -> TreeElement? { (try? run.app.snapshot()).map(TreeElement.init) }

  private let noPage = "Safari shows no web page. Open one, or give its address."
  private let nothingHere = "VoiceOver finds nothing on the page. It can be empty, or not ready yet."

  private mutating func walk(steps: inout Int, _ trail: inout Trail) throws -> String {
    let name = run.app.label

    try run.turnOff()
    // Not in Safari: a page whose elements anyone reads before VoiceOver does loses its heading levels, and says texts twice.
    if !isBrowser { trail.before = tree() }
    let screen = try Screen(pictures: pictures, onPage: isBrowser)
    trail.statusBar = screen.statusBar
    try run.check()
    try run.voiceOver.enable()

    var first = try moveToFirst(appName: name, on: screen, &trail)
    // Safari's controls can also come before the page.
    var controls = 0
    while try isControl(first) {
      if page?.isEmpty == true { throw Failure(noPage) }
      controls += 1
      if controls > 20 { throw Failure(nothingHere) }
      first = try next(run.voiceOver.moveForward, after: Standstill(heard: first.text), on: screen)
      first.ring = sureRing(first, on: screen)
      trail.start(first.text, ring: first.ring)
    }
    if page != nil, first.logged?.isNowhere == true {
      first = try next(run.voiceOver.moveForward, after: Standstill(heard: first.text), on: screen)
      if try isControl(first) { throw Failure(nothingHere) }
      first.ring = sureRing(first, on: screen)
      trail.start(first.text, ring: first.ring)
    }
    first.logged?.before = []
    var index = 1
    steps = 1
    try write(first, on: screen, index: index)
    try pauseAfterLine()
    var standstill = Standstill(heard: first.text)
    // Where the ring was: as it was drawn, and only when it was sure.
    var (place, surePlace) = (first.drawn, first.ring)
    for _ in 0..<maxMoves {
      var move = try next(run.voiceOver.moveForward, after: standstill, on: screen)
      // On a busy machine VoiceOver's ring can come seconds after its words. If something else changed too, a list can
      // also have scrolled by exactly one row: then only after a slow move. One mostly takes 0.5 to 1 second.
      let limit = Date(timeIntervalSinceNow: 5)
      while move.ring != nil, !move.isInPlace, move.text != standstill.heard || move.isElsewhere,
        move.moved == false && move.ring == place || move.seconds > 1.5 && move.ring == surePlace, Date() < limit
      {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        try run.check()
        (move.moved, move.ring) = try screen.look(sameWords: false, again: true)
      }
      place = move.ring
      move.believeLog()
      move.moved = move.moved ?? move.logged?.moved
      if move.moved != false, try isControl(move) {
        try writeHeard((move.logged.map { $0.before + $0.after } ?? []) + log.takeRest())
        try checkPage()
        return "page-end"
      }
      move.ring = sureRing(move, on: screen)
      surePlace = move.ring
      trail.add(move.text, ring: move.ring)
      standstill.add(move.text, moved: move.moved)
      if move.moved == false {
        try write(move, on: screen)
      } else {
        index += 1
        if standstill.repeats == 0 { steps += 1 }
        try write(move, on: screen, index: index, repeats: standstill.repeats)
      }
      try pauseAfterLine()
      if let reason = standstill.end(maxRepeats: maxRepeats, maxSilent: maxSilent) {
        try writeHeard(log.takeRest())
        if page != nil { try checkPage() }
        return reason
      }
    }
    try writeHeard(log.takeRest())
    if page != nil { try checkPage() }
    return "limit"
  }

  /// VoiceOver mostly starts on the first element, but an app or iOS can put it elsewhere. So go back until it stands
  /// still, by the same rules as at the end. The first text has the app's name in it, "selected MyApp Home Button"; the
  /// moves back give the plain text. When the tree still has elements above, moves were perhaps lost: then it goes back
  /// once more.
  private mutating func moveToFirst(appName: String, on screen: Screen, _ trail: inout Trail) throws -> Move {
    let limit = isBrowser ? 500 : 200
    var found: Move?
    let words = try move(firstSpeech, on: screen, isLogged: false).text
    let landed = log.land(on: words)
    let landing = words?.replacingOccurrences(of: "\(appName) ", with: "")
    var standstill = Standstill(heard: landing)
    for _ in 0..<limit {
      var move = try next(run.voiceOver.moveBackward, after: standstill, on: screen)
      move.believeLog()
      if found != nil { found = move }
      standstill.add(move.text, moved: move.moved)
      guard standstill.end(maxRepeats: maxRepeats, maxSilent: maxSilent) != nil else { continue }
      if isBrowser, trail.before == nil {
        let app = try firstTree()
        try checkQuestion(in: app)
        page = Page(in: app)
        guard let page else { throw Failure(noPage) }
        trail.before = page.root
      }
      move.ring = sureRing(move, on: screen)
      // VoiceOver stayed without a word, so these are its first words still, with the app's name.
      if let landed, move.text == landed, let name = landed.range(of: "\(appName) ") {
        move.text = landed.replacingCharacters(in: name, with: "")
      }
      trail.start(move.text, ring: move.ring)
      if found != nil || !trail.seemsLate { return move }
      found = move
      standstill = Standstill(heard: move.text)
    }
    if let found {
      trail.start(found.text, ring: found.ring)
      return found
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
    move.moved = standstill.checked(move.moved, text: move.text, ring: move.ring) ?? move.logged?.moved
    return move
  }

  private func move(
    _ call: () throws -> XCUIVoiceOverService.Output, on screen: Screen, heard: String? = nil,
    isLogged: Bool = true
  ) throws -> Move {
    let (start, date) = (ContinuousClock.now, Date())
    var text: String?
    do {
      text = try call().utterance
    } catch XCUIVoiceOverService.Error.noSpeech {
      text = nil
    }
    let seconds = (ContinuousClock.now - start) / .seconds(1)
    var logged = isLogged ? log.answer(to: text, since: date) : nil
    // In an app the picture alone tells it, so that two elements at the same place stay one step, as in saved walks.
    if !isBrowser { logged?.isElsewhere = false }
    // The same words with other spaces stay as Apple gives them.
    if let words = logged?.words, words.squeezed != text?.squeezed { text = words }
    let (moved, ring) = try screen.look(sameWords: text != nil && text == heard)
    return Move(text: text, seconds: seconds, moved: moved, ring: ring, drawn: ring, logged: logged)
  }

  /// Safari scrolls a moment after VoiceOver drew its ring, and VoiceOver often leaves the ring at the old place, which its
  /// log has too. So on a page a ring counts only when nothing but the rings changed since the picture before, and when the
  /// element in the log has it inside: a checkbox has its label in its frame, and the ring is around the box alone.
  private func sureRing(_ move: Move, on screen: Screen) -> Ring? {
    guard page != nil, let ring = move.ring else { return move.ring }
    let frame = move.logged?.place?.frame.insetBy(dx: -2, dy: -2)
    let isInside = frame?.contains(CGRect(x: ring.x, y: ring.y, width: ring.width, height: ring.height)) ?? true
    return screen.stoodStill && isInside ? ring : nil
  }

  /// Whether VoiceOver is on one of Safari's own controls, outside of the page. A question of iOS over the page is an error.
  private mutating func isControl(_ move: Move) throws -> Bool {
    guard let page else { return false }
    if move.logged?.here?.app == "com.apple.springboard" {
      throw Failure("Something of iOS is over the page, such as a question. Answer it on the simulator, and walk again.")
    }
    if let isControl = page.isControl(move.text, move.logged?.here) { return isControl }
    self.page = tree().flatMap(Page.init) ?? page
    return self.page?.isControl(move.text, move.logged?.here, isNew: true) ?? false
  }

  private func firstTree() throws -> TreeElement {
    for look in 1...4 { // iOS can refuse it for a moment
      if look > 1 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5)) }
      try run.check()
      if let app = tree() { return app }
    }
    throw Failure("The page could not be read. Walk again.")
  }

  /// Safari's own dialog, such as an alert that the page asked for, takes VoiceOver out of the page and then on to Safari's
  /// buttons. That looks like the end of the page, and the rest was not heard.
  private func checkPage() throws {
    for look in 1...4 { // a page that changes right now can be without elements for a moment
      if look > 1 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5)) }
      try run.check()
      let start = ContinuousClock.now
      guard let app = tree() else { continue }
      try checkQuestion(in: app)
      // Of a page with about 50,000 elements Apple gives the tree without them, after more than 10 seconds. A page that is
      // gone is read in less than one.
      if Page(in: app)?.hasElements == true || ContinuousClock.now - start > .seconds(5) { return }
    }
    throw Failure(
      "The page is not in front any more: something is over it, or Safari left it. Look at the simulator, and walk again.")
  }

  private func checkQuestion(in app: TreeElement) throws {
    guard let question = Page.question(in: app) else { return }
    let words = question.isEmpty ? "" : ": \"\(question)\""
    throw Failure("Something of Safari is over the page\(words). Answer it on the simulator, and walk again.")
  }

  /// What the app or the page said by itself, each in a line of its own.
  private func writeHeard(_ texts: [String]) throws {
    for text in texts { try run.output.write([("type", "heard"), ("utterance", text)]) }
  }

  /// Without an index it is a move that stayed.
  private func write(_ move: Move, on screen: Screen, index: Int? = nil, repeats: Int = 0) throws {
    try writeHeard(move.logged?.before ?? [])
    var fields: [(String, any Encodable)] = [("type", index == nil ? "stay" : "step")]
    if let index { fields.append(("index", index)) }
    fields.append(("utterance", move.text))
    if let text = move.text {
      fields.append(("possiblyTruncated", move.logged?.isSaid != true && text.utf16.count == 64))
    } else {
      fields.append(("error", "noSpeech"))
    }
    if repeats > 0 { fields.append(("repeat", repeats)) }
    fields.append(("moved", move.moved))
    fields.append(("ring", move.ring))
    fields.append(("seconds", (move.seconds * 100).rounded() / 100))
    if let name = try screen.keepLast() { fields.append(("picture", name)) }
    try run.output.write(fields)
    try writeHeard(move.logged?.after ?? [])
  }
}
