// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import CoreGraphics
import Foundation

/// VoiceOver's own debug log, which `run.sh` writes into a file while a walk runs. Apple's call cuts a text at 64
/// characters and gives the last one that was said, whoever said it; the log has every text whole, and the element.
/// Apple does not document it. So without lines that fit the call, a walk goes on with what the call gave.
final class VoiceLog {
  /// The element that VoiceOver went to.
  struct Place: Equatable {
    /// Its address in VoiceOver's memory, which tells two elements with the same words apart.
    let id, label: String
    let frame: CGRect
    /// The bundle ID of the app that it belongs to.
    var app: String?
  }

  /// A move has these lines, in this order: that VoiceOver is asked to move, and from where; the words; and the new
  /// element, when there is one. What the app or a page says by itself has no move in front of it.
  enum Note {
    /// `isNowhere`: VoiceOver is on no element, as on an empty page.
    case move(Date, from: Place?, isNowhere: Bool)
    case said(String, isQueued: Bool)
    case came(Place)
  }

  struct Answer {
    /// Nil when VoiceOver said nothing.
    var words: String?
    /// False when this move has no words in the log. At the last element VoiceOver can be silent, and Apple's call then
    /// gives what it said before.
    var isSaid = true
    /// The element that VoiceOver came to. Nil when it stayed.
    var place: Place?
    /// Where VoiceOver is, also when it stayed. After a scroll the frame can be the old one.
    var here: Place?
    var moved: Bool?
    /// Whether the new element has other words or another place. An app can make the same one anew at each move.
    var isElsewhere = false
    /// Whether VoiceOver was on no element, and came to none.
    var isNowhere = false
    /// What was said by itself, before this move and after it.
    var before: [String] = []
    var after: [String] = []
  }

  /// After so many moves in a row without an answer, the log is not asked any more.
  private static let maxMisses = 3

  private let path: String
  private var offset: UInt64 = 0
  private var rest = Data()
  private var notes: [Note] = []
  private var misses = 0
  /// Whether this walk had a line with a new element. Until then nobody knows where VoiceOver is after a move.
  private var hasPlaces = false
  /// Where the last move began.
  private var origin: String?
  /// What Apple's call gave at those moves. It is in the lines of the walk already.
  private var unanswered: [String] = []
  /// What VoiceOver said last, for a line of the walk.
  private var heard: String?

  init(path: String) { self.path = path }

  /// VoiceOver's first words, which no move asked for, whole when the log has them. `text` is what Apple's call gave.
  func land(on text: String?) -> String? {
    Thread.sleep(forTimeInterval: 0.05)
    read()
    heard = Self.split(notes[...]).byItself.first { text.map($0.begins) ?? false } ?? text
    notes = []
    return heard
  }

  /// What the log says about the move that began at `start`, or nil when it does not say it in time. `text` is what
  /// Apple's call gave.
  func answer(to text: String?, since start: Date) -> Answer? {
    guard misses < Self.maxMisses else { return nil }
    let limit = Date(timeIntervalSinceNow: 1)
    // The element comes a millisecond after the words, and at the last element it never comes.
    var patience = 15
    while true {
      read()
      guard misses < Self.maxMisses else { return nil }
      let isLast = Date() >= limit
      let answer = Self.answer(in: notes, to: text, since: start, heard: heard)
      if var answer, isLast || answer.isSaid && (answer.place != nil || patience == 0) {
        answer.before = withoutAnswered(answer.before)
        if !hasPlaces, !answer.isNowhere { (answer.here, answer.moved) = (nil, nil) }
        // Without words, the line of the move stays: when they come all the same, they are not said by themselves.
        notes = answer.isSaid ? [] : notes.last { if case .move = $0 { true } else { false } }.map { [$0] } ?? []
        (misses, heard) = (0, answer.words ?? text)
        return answer
      }
      if isLast { break }
      if answer?.isSaid == true { patience -= 1 }
      Thread.sleep(forTimeInterval: 0.02)
    }
    misses += 1
    heard = text
    if let text { unanswered.append(text) }
    if misses == Self.maxMisses { giveUp() }
    return nil
  }

  private func giveUp() {
    misses = Self.maxMisses
    // run.sh looks for this file, and says it.
    FileManager.default.createFile(atPath: path + ".lost", contents: nil)
  }

  /// What was said since the last move.
  func takeRest() -> [String] {
    guard misses < Self.maxMisses else { return [] }
    read()
    defer { notes = [] }
    return withoutAnswered(Self.split(notes[...]).byItself)
  }

  private func withoutAnswered(_ texts: [String]) -> [String] {
    defer { unanswered = [] }
    return texts.filter { text in
      guard let index = unanswered.firstIndex(where: text.begins) else { return true }
      unanswered.remove(at: index)
      return false
    }
  }

  static func answer(in notes: [Note], to text: String?, since start: Date, heard: String?) -> Answer? {
    // A line of the move before can come late.
    let isThis = { (note: Note) in if case .move(let date, _, _) = note { date >= start } else { false } }
    guard let move = notes.lastIndex(where: isThis), case .move(_, let from, let isNowhere) = notes[move] else { return nil }
    var answer = Answer(before: split(notes[..<move]).byItself)
    for case .came(let place) in notes[move...] { answer.place = place }
    let said = split(notes[move...], label: answer.place?.label)
    (answer.words, answer.after, answer.isSaid) = (said.words, said.byItself, said.words != nil)
    if let text, answer.words == nil {
      let isOther = (answer.before + answer.after).contains { $0.begins(with: text) }
      guard answer.place == nil, let heard, isOther || heard.begins(with: text) else { return nil }
      answer.words = heard
    }
    if let text, let words = answer.words, answer.isSaid {
      // Apple's text begins the words, or the page said it by itself. The label of the new element says so too, when
      // something was said that this log does not have, such as "Web page loaded".
      if !words.begins(with: text), !(answer.before + answer.after).contains(where: { $0.begins(with: text) }) {
        guard let label = answer.place?.label.squeezed, !label.isEmpty, words.squeezed.contains(label) else { return nil }
        answer.after.append(text)
      }
    }
    answer.isNowhere = isNowhere && answer.place == nil
    answer.here = answer.place ?? from
    if let new = answer.place, let from { answer.isElsewhere = new.label != from.label || new.frame != from.frame }
    if let new = answer.place, new.id != from?.id {
      answer.moved = from == nil ? nil : true
    } else if (answer.words ?? text)?.squeezed == heard?.squeezed {
      answer.moved = false
    }
    return answer
  }

  /// The first text after a move that did not wait for others is the element's, and the others were said by themselves.
  /// With the `label` of the new element, the first one that has it: an alert can come in between.
  private static func split(_ notes: ArraySlice<Note>, label: String? = nil) -> (words: String?, byItself: [String]) {
    let isIn = { (text: String) in label.map { !$0.isEmpty && text.squeezed.contains($0.squeezed) } ?? false }
    let hasLabel = notes.contains { if case .said(let text, false) = $0 { isIn(text) } else { false } }
    var words: String?
    var byItself: [String] = []
    var isAsked = false
    for note in notes {
      switch note {
      case .move: isAsked = true
      case .said(let text, let isQueued):
        if isAsked, !isQueued, !hasLabel || isIn(text) { (words, isAsked) = (text, false) } else { byItself.append(text) }
      case .came: break
      }
    }
    return (words, byItself)
  }

  private func read() {
    guard let file = FileHandle(forReadingAtPath: path) else { return }
    defer { try? file.close() }
    try? file.seek(toOffset: offset)
    guard let data = try? file.readToEnd(), !data.isEmpty else { return }
    offset += UInt64(data.count)
    var lines = (rest + data).split(separator: 10, omittingEmptySubsequences: false)
    rest = Data(lines.removeLast())
    let new = lines.compactMap { Self.note(Data($0)) }
    notes += new
    for note in new { watch(note) }
  }

  /// Without the lines with the new element, the words still come. So when this walk never had such a line, and a move
  /// begins at another element than the one before it, give up: that is said on stderr.
  private func watch(_ note: Note) {
    switch note {
    case .came: hasPlaces = true
    case .move(_, let from?, _):
      if !hasPlaces, misses < Self.maxMisses, let origin, origin != from.id { giveUp() }
      origin = from.id
    default: break
    }
  }

  /// Nil for a line that is none of the three, and for one whose text iOS keeps to itself.
  static func note(_ line: Data) -> Note? {
    guard let fields = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
      let message = fields["eventMessage"] as? String
    else { return nil }
    if message.hasPrefix("SEND req") {
      let texts = message.matches(of: /Action: '((?s:.*?))'\s*(?=Action: '|Does not interrupt|$)/).map { String($0.1) }
      let text = texts.filter { !$0.isEmpty }.joined(separator: " ")
      return text.isEmpty || text.contains("<private>") ? nil : .said(text, isQueued: message.hasSuffix("Does not interrupt"))
    }
    if message.hasPrefix("Will set element:") { return place(message).map(Note.came) }
    guard message.hasPrefix("ElementMovement decision:"), let time = fields["timestamp"] as? String,
      let date = date(time)
    else { return nil }
    return .move(date, from: place(message), isNowhere: message.contains("current=(null)"))
  }

  /// `2027-01-01 10:17:47.321497+0100`
  private static func date(_ text: String) -> Date? {
    guard let match = text.wholeMatch(of: /(.{19})\.([0-9]+)([-+][0-9]{4})/), let part = Double("0.\(match.2)") else {
      return nil
    }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ssZ"
    return formatter.date(from: "\(match.1)\(match.3)")?.addingTimeInterval(part)
  }

  /// `VOTElement 0x1 { <AXUIElement: 0x2> } The label {{16, 89}, {164, 43}} com.example.app`
  private static func place(_ message: String) -> Place? {
    let pattern =
      /<AXUIElement: (0x[0-9a-f]+)> \}((?s:.*)) \{\{([-0-9.e]+), ([-0-9.e]+)\}, \{([-0-9.e]+), ([-0-9.e]+)\}\}(?: ([-.A-Za-z0-9]+))?/
    guard let match = message.firstMatch(of: pattern) else { return nil }
    let numbers = [match.3, match.4, match.5, match.6].compactMap { Double($0) }
    guard numbers.count == 4 else { return nil }
    return Place(
      id: String(match.1), label: String(match.2).trimmingCharacters(in: .whitespaces),
      frame: CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]),
      app: match.7.map(String.init))
  }
}

extension String {
  /// Apple's call and the log have other spaces and line ends in the same words.
  var squeezed: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }

  /// Apple cuts between two UTF-16 units, so also through an emoji or an accent.
  func begins(with text: String) -> Bool {
    var start = Array(text.squeezed.utf16)
    if start.last == 0xFFFD { start.removeLast() }
    return squeezed.utf16.starts(with: start)
  }
}
