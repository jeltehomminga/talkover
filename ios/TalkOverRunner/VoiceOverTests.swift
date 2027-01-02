// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// Not tests, but the five things `run.sh` can start. xcodebuild can only start test methods.
@MainActor
final class VoiceOverTests: XCTestCase {
  func testWalk() throws {
    var walk = try Walk(Parameters())
    try walk()
  }

  func testAudit() throws {
    try Audit(Parameters())()
  }

  func testTree() throws {
    try Tree(Parameters())()
  }

  func testTurn() throws {
    try Turn(Parameters())()
  }

  func testTurnOff() throws {
    try XCUIDevice.shared.voiceOverService.disable()
  }
}
