// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// Checks a whole walk on the Mac: the real Walk.swift with the stand-in of XCTest.swift. test-run.sh builds this, and
// starts it once for each scene, with its name.
import Foundation

var failed = false

@MainActor
func check(_ name: String, _ passed: Bool, _ lines: [String]) {
  print(passed ? "ok    \(name)" : "FAIL  \(name)")
  if !passed {
    failed = true
    for line in lines { print("      \(line)") }
  }
}

let folder = FileManager.default.temporaryDirectory.appending(path: "walk-\(getpid())").path
try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
// Without a source the run loop does not wait.
RunLoop.current.add(Port(), forMode: .default)

/// The lines of a walk, as "step Row 1 Button", with "no ring" after the steps without one, and "end page-end".
@MainActor
func walk(
  _ labels: [String], isPage: Bool = true, start: Int = 0, pitch: Double = 30, most: Int = 60, _ setUp: (World) -> Void = { _ in }
) throws -> [String] {
  let (output, log) = ("\(folder)/out.jsonl", "\(folder)/voice.ndjson")
  for file in [output, log] { FileManager.default.createFile(atPath: file, contents: nil) }
  World.now = World(labels, isPage: isPage, start: start, pitch: pitch, log: log)
  setUp(World.now)
  for (name, value) in [
    "OUTPUT": output, "VOICE_LOG": log, "STOP": "\(folder)/stop", "PID": "\(getpid())", "XCODE": "27.2",
    "BUNDLE_ID": World.now.bundleId, "BROWSER_VERSION": isPage ? "27.2" : "",
    "MAX_REPEATS": "2", "MAX_SILENT": "3", "MAX_MOVES": "\(most)", "PAUSE": "0",
  ] { setenv("TALKOVER_\(name)", value, 1) }
  var walk = try Walk(Parameters())
  try walk()
  return try String(contentsOfFile: output, encoding: .utf8).split(separator: "\n").dropFirst().map { line in
    let fields = try JSONSerialization.jsonObject(with: Data(line.utf8)) as! [String: Any]
    let words = ["type", "utterance", "reason", "message"].compactMap { fields[$0] as? String }
    return (words + (fields["ring"] is NSNull ? ["no ring"] : [])).joined(separator: " ")
  }
}

/// A step for each of these, and no ring where the numbers say so: a page scrolls after VoiceOver drew its ring.
func steps(_ labels: [String], noRing: Set<Int> = []) -> [String] {
  labels.enumerated().map { "step \($1) Button" + (noRing.contains($0) ? " no ring" : "") }
}

let rows = (1...12).map { "Row \($0)" }
let four = Array(rows[..<4])
/// How a walk of an app with those four ends.
let stays = ["stay Row 4 Button", "stay Row 4 Button", "end stayed"]

switch CommandLine.arguments.last {
case "late":
  let lines = try walk(rows) { $0.late = [7: 2, 8: 2] }
  check(
    "a page that scrolls, rings that come late: every element is a step with its ring, and nothing of Safari",
    lines == steps(rows, noRing: [6, 9]) + ["end page-end"], lines)
case "alert":
  for (name, after) in [("in the middle of a page", 8), ("before the first element", 0)] {
    let lines = try walk(rows) { $0.alert = (["Are you still there?", "OK"], after) }
    let end = "end error Something of Safari is over the page: \"Are you still there?\". Answer it on the simulator, and walk again."
    check("an alert of Safari \(name): an error with its words", lines.last == end, lines)
  }
  let lines = try walk(rows) { ($0.alert, $0.alertHasNoWords) = ((["Are you still there?", "OK"], 8), true) }
  let gone = "end error The page is not in front any more: something is over it, or Safari left it. Look at the simulator, and walk again."
  check("a page that is gone from the tree at the end, and nothing known is over it: an error too", lines.last == gone, lines)
  let held = try walk(rows) { ($0.alert, $0.alertHolds) = ((["Are you still there?", "OK"], 8), true) }
  check("an alert that VoiceOver does not get out of: the same", held.last?.hasPrefix("end error Something of Safari") == true, held)
  let mute = try walk(rows) { ($0.alert, $0.alertHolds) = ((["", "OK"], 8), true) }
  check(
    "an alert without words", mute.last == "end error Something of Safari is over the page. Answer it on the simulator, and walk again.",
    mute)
case "limit":
  let lines = try walk(rows, most: 7) { $0.alert = (["Are you still there?", "OK"], 7) }
  check(
    "an alert at the last move of --max-steps: an error", lines.last?.hasPrefix("end error Something of Safari") == true, lines)
  let all = try walk(rows, most: 7)
  check("without one it is the limit", all == steps(Array(rows[..<8]), noRing: [6]) + ["end limit"], all)
case "late_tree":
  let lines = try walk(four) { ($0.unreadable, $0.empty) = (1, 2) }
  check("a page that cannot be read at its end for a moment: still its end", lines == steps(four) + ["end page-end"], lines)
  let gone = try walk(four) { $0.unreadable = 9 }
  check("and for longer: an error", gone.last?.hasPrefix("end error The page is not in front any more") == true, gone)
case "first_tree":
  let lines = try walk(four) { $0.unreadableAtFirst = 2 }
  check("a page that cannot be read at its start for a moment", lines == steps(four) + ["end page-end"], lines)
  let never = try walk(four) { $0.unreadableAtFirst = 9 }
  check("and for longer: an error, and no walk of Safari's buttons", never == ["end error The page could not be read. Walk again."], never)
case "huge":
  let lines = try walk(four) { $0.hugeTree = 5.1 }
  check("a page too large for its tree: its end is its end", lines == steps(four) + ["end page-end"], lines)
case "never":
  let lines = try walk(rows) { $0.late = [7: .max] }
  check(
    "a page, a ring that does not come: the element is a step without a ring",
    lines == steps(rows, noRing: [6, 7, 9]) + ["end page-end"], lines)
case "in_an_app": // as before: the picture alone tells it
  let late = try walk(four, isPage: false) { $0.late = [1: .max] }
  check(
    "an app, a ring that does not come: the element is a stay",
    late == [steps(four)[0], "stay Row 2 Button"] + steps(four)[2...] + stays, late)
  let lines = try walk(Array(four[..<2]), isPage: false, pitch: 0)
  check(
    "an app, two elements at the same place: one step",
    lines == ["step Row 1 Button", "stay Row 2 Button", "stay Row 2 Button", "end stayed"], lines)
case "one_place":
  let lines = try walk(four, pitch: 0)
  check("a page, elements at the same place: each is a step with its ring", lines == steps(four) + ["end page-end"], lines)
  let (pictures, moves) = (World.now.pictures, World.now.moves)
  check("and none waits for another ring", pictures == moves + 2, ["\(pictures) pictures, \(moves) moves"])
case "anew":
  let lines = try walk(four) { $0.remakesEnds = true }
  check(
    "a page that makes its first element anew at each move: the walk begins there", lines == steps(four) + ["end page-end"],
    lines)
case "same":
  let labels = Array(repeating: "Add", count: 6)
  let lines = try walk(labels) { $0.late = [2: 2, 3: 2] }
  check(
    "rows with the same words, rings that come late: each is a step with its ring",
    lines == steps(labels) + ["end page-end"], lines)
case "first":
  // The fifth picture is the last one before the first line.
  let lines = try walk(four) { ($0.late, $0.loading) = ([1: 2], 5) }
  check(
    "a page that still loads at the first element, then a ring that comes late: the step has its ring",
    lines == steps(four, noRing: [0]) + ["end page-end"], lines)
case "back":
  let labels = ["Row 1", "Add", "Add", "Add", "Add", "Row 6"]
  let lines = try walk(labels, start: 5) { $0.late = [3: 1, 2: 1] }
  check(
    "late rings at rows with the same words on the way back: the walk begins at the first element",
    lines == steps(labels) + ["end page-end"], lines)
case "fits":
  let page = try walk(four)
  check("a page that fits on the screen", page == steps(four) + ["end page-end"], page)
  let app = try walk(four, isPage: false)
  check("an app that fits on the screen", app == steps(four) + stays, app)
case "old":
  // Each move scrolls by one row, so every ring is at the same place.
  let lines = try walk(rows, pitch: 90) { $0.ringStaysOld = true }
  check(
    "a ring that stays at the old place after each scroll: every element is a step",
    lines == steps(rows, noRing: Set(2...11)) + ["end page-end"], lines)
  // One more before VoiceOver is on, and one at its first words.
  let (pictures, moves) = (World.now.pictures, World.now.moves)
  check("and no move waits for another ring", pictures == moves + 2, ["\(pictures) pictures, \(moves) moves"])
case "slow":
  _ = try walk(Array(rows[..<6]), pitch: 90) { ($0.ringStaysOld, $0.slow, $0.hasLog) = (true, 1.6, false) }
  let (pictures, moves) = (World.now.pictures, World.now.moves)
  check("nor does a slow one, as on a busy Mac", pictures == moves + 2, ["\(pictures) pictures, \(moves) moves"])
default:
  print("FAIL  there is no such scene")
  failed = true
}

try FileManager.default.removeItem(atPath: folder)
exit(failed ? 1 : 0)
