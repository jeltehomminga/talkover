// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// What a walk, an audit and a tree dump share: the parameters from `run.sh`, the app, the first and the last line, and when to stop.
@MainActor
struct Run {
  static let version = "0.16.0"

  let app: XCUIApplication
  let bundleId: String
  let output: JSONLines
  let voiceOver = XCUIDevice.shared.voiceOverService
  private let name: String
  private let parameters: Parameters
  private let stopFile: String
  private let starter: pid_t

  init(_ name: String, _ parameters: Parameters) throws {
    self.name = name
    self.parameters = parameters
    bundleId = try parameters.text("BUNDLE_ID")
    app = XCUIApplication(bundleIdentifier: bundleId)
    output = JSONLines(path: try parameters.text("OUTPUT"))
    stopFile = try parameters.text("STOP")
    starter = pid_t(try parameters.number("PID"))
  }

  /// `work` gives the reason for the `end` line, `results` the fields after it. They are there after an error too.
  func callAsFunction(_ work: () throws -> String, results: () -> [(String, any Encodable)]) throws {
    var start: [(String, any Encodable)] = [
      ("type", "start"), ("runner", Self.version), ("xcode", try parameters.text("XCODE")),
      ("ios", UIDevice.current.systemVersion), ("bundleId", bundleId),
    ]
    let browserVersion = try parameters.text("BROWSER_VERSION")
    if !browserVersion.isEmpty { start += [("browser", "Safari"), ("browserVersion", browserVersion)] }
    try output.write(start)
    var reason = "error"
    var message: String?
    do {
      try bringToFront()
      reason = try work()
    } catch {
      message = error.localizedDescription
    }
    // Before the `end` line: whoever reads that line may count on VoiceOver being off.
    do {
      try turnOff()
    } catch {
      reason = "error"
      message = [message, "VoiceOver did not go off: \(error.localizedDescription)"].compactMap { $0 }.joined(separator: " ")
    }
    var end: [(String, any Encodable)] = [("type", "end"), ("reason", reason)]
    if let message { end.append(("message", message)) }
    try output.write(end + results())
  }

  /// Call this before everything that takes long.
  func check() throws {
    if FileManager.default.fileExists(atPath: stopFile) { throw Failure("The \(name) was stopped.") }
    if kill(starter, 0) == -1, errno == ESRCH { throw Failure("The command that started the \(name) is gone.") }
  }

  func checkFront() throws {
    guard app.state == .runningForeground else { throw Failure("\(bundleId) is no longer in front.") }
  }

  func turnOff() throws {
    guard voiceOver.isEnabled else { return }
    try voiceOver.disable()
    if voiceOver.isEnabled { throw Failure("it is still on.") }
  }

  private func bringToFront() throws {
    guard [.runningForeground, .runningBackground, .runningBackgroundSuspended].contains(app.state) else {
      throw Failure("\(bundleId) is not running. Start it and open the screen to \(name).")
    }
    // Not launch(): that starts the app again, on its first screen.
    app.activate()
    guard app.wait(for: .runningForeground, timeout: 10) else { throw Failure("\(bundleId) did not come to the front.") }
  }
}

/// What `run.sh` hands over in environment variables.
struct Parameters {
  private let environment = ProcessInfo.processInfo.environment

  func text(_ name: String) throws -> String {
    guard let text = environment["TALKOVER_\(name)"] else {
      throw XCTSkip("TALKOVER_\(name) is not set. Start the runner with run.sh.")
    }
    return text
  }

  func number(_ name: String) throws -> Int {
    guard let number = Int(try text(name)) else { throw Failure("TALKOVER_\(name) is not a number.") }
    return number
  }

  func seconds(_ name: String) throws -> Double {
    guard let seconds = Double(try text(name)) else { throw Failure("TALKOVER_\(name) is not a number.") }
    return seconds
  }
}

struct Failure: LocalizedError {
  let errorDescription: String?

  init(_ message: String) { errorDescription = message }
}
