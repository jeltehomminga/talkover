// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import XCTest

/// Sees in screenshots where VoiceOver is. With a folder for pictures it also keeps them there as PNG files.
@MainActor
final class Screen {
  let statusBar: Double
  private let isDark = XCUIDevice.shared.appearance == .dark
  private let onPage: Bool
  private let pictures: URL?
  private var last, before: Sight
  private var lastShot: XCUIScreenshot?
  private var kept = 0

  /// Call this before VoiceOver is on. With `pictures`, the screen as it is now goes there as `before.png`.
  init(pictures: String?, onPage: Bool) throws {
    self.onPage = onPage
    // The status bar belongs to SpringBoard and not to the app.
    let bar = XCUIApplication(bundleIdentifier: "com.apple.springboard").statusBars.firstMatch
    let frame = bar.exists ? bar.frame : .zero
    statusBar = frame.minY == 0 && frame.height < 100 ? frame.height : 0
    self.pictures = pictures.map { URL(fileURLWithPath: $0, isDirectory: true) }
    let (shot, picture) = try Self.shoot(isDark: isDark)
    last = Sight(beforeVoiceOver: picture)
    before = last
    try keep(shot, as: "before.png")
  }

  /// `again`: the last picture came too early, and this one takes its place.
  func look(sameWords: Bool, again: Bool = false) throws -> (moved: Bool?, ring: Ring?) {
    let (shot, picture) = try Self.shoot(isDark: isDark)
    // Only one screenshot at a time stays in memory.
    if pictures != nil { lastShot = shot }
    if !again { before = last }
    last = Sight(picture, after: before, sameWords: sameWords, onPage: onPage)
    return (last.moved(since: before, statusBar: statusBar), last.ring)
  }

  /// Whether nothing on the screen changed between the last two pictures, except VoiceOver's rings.
  var stoodStill: Bool { last.stoodStill(since: before, statusBar: statusBar) }

  /// Writes the screenshot of the last look as 001.png, 002.png and so on, and gives its name. Nil without a folder.
  func keepLast() throws -> String? {
    guard pictures != nil, let lastShot else { return nil }
    kept += 1
    let name = String(format: "%03d.png", kept)
    try keep(lastShot, as: name)
    return name
  }

  private func keep(_ shot: XCUIScreenshot, as name: String) throws {
    guard let pictures else { return }
    try autoreleasepool { try shot.pngRepresentation.write(to: pictures.appendingPathComponent(name)) }
  }

  private static func shoot(isDark: Bool) throws -> (XCUIScreenshot, Picture) {
    // Without the pool every screenshot of the walk stays in memory until the end.
    try autoreleasepool {
      let shot = XCUIScreen.main.screenshot()
      let image = shot.image
      // A turned screen has its pixels in another order: 0 finds no ring.
      let scale = image.imageOrientation == .up ? Int(image.scale) : 0
      guard let pixels = image.cgImage, let picture = Picture(pixels, scale: scale, isDark: isDark) else {
        throw Failure("A screenshot could not be read.")
      }
      return (shot, picture)
    }
  }
}
