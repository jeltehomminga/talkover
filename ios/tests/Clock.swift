// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
// The time of the checks. Only the waits of the sources move it, so that no limit runs out because a Mac is busy. What is
// declared here goes before what Foundation has.
import Foundation

nonisolated(unsafe) private var seconds = 0.0
nonisolated(unsafe) private var later: [(time: Double, work: () -> Void)] = []

private func pass(_ time: Double) {
  seconds += max(0, time)
  let due = later.filter { $0.time <= seconds }
  later.removeAll { $0.time <= seconds }
  for (_, work) in due { work() }
}

/// Does this when so many seconds have passed.
func wait(_ time: Double, then work: @escaping () -> Void) {
  later.append((seconds + time, work))
  pass(0)
}

extension Date {
  init() { self.init(timeIntervalSinceNow: 0) }
  init(timeIntervalSinceNow time: TimeInterval) { self.init(timeIntervalSinceReferenceDate: 820_000_000 + seconds + time) }
}
extension RunLoop {
  @nonobjc func run(until limit: Date) { pass(limit.timeIntervalSince(Date())) }
}
extension Thread {
  @nonobjc static func sleep(forTimeInterval time: TimeInterval) { pass(time) }
}
extension ContinuousClock {
  private static let start = Instant.now
  static var now: Instant { start.advanced(by: .seconds(seconds)) }
}
