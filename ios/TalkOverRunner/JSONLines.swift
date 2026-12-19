// SPDX-FileCopyrightText: 2026 The TalkOver contributors
// SPDX-License-Identifier: Apache-2.0
import Foundation

/// Appends JSON lines to a file that another process is reading.
struct JSONLines {
  /// Goes up when a field of a line is renamed, removed, or changes its type or meaning. New fields keep it.
  static let schemaVersion = 1

  let path: String

  /// Takes a list and not an `Encodable` type: JSONEncoder does not keep the order of keys, and people read these lines too.
  /// `schemaVersion` comes right after the first field, `type`.
  func write(_ fields: [(String, any Encodable)]) throws {
    var fields = fields
    fields.insert(("schemaVersion", Self.schemaVersion), at: min(1, fields.count))
    // Node's readline also ends a line at these two.
    let line = try object(fields).replacingOccurrences(of: "\u{2028}", with: "\\u2028")
      .replacingOccurrences(of: "\u{2029}", with: "\\u2029") + "\n"
    let file = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    defer { try? file.close() }
    try file.seekToEnd()
    // One write per line, so that the reader does not see half a line.
    try file.write(contentsOf: Data(line.utf8))
  }

  private func object(_ fields: [(String, any Encodable)]) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
    let pairs = try fields.map { key, value in
      if let objects = value as? [any JSONObject] {
        return "\"\(key)\":[" + (try objects.map { try object($0.fields) }.joined(separator: ",")) + "]"
      }
      return "\"\(key)\":" + (try (value as? any JSONObject).map { try object($0.fields) }
        ?? String(decoding: try encoder.encode(value), as: UTF8.self))
    }
    return "{\(pairs.joined(separator: ","))}"
  }
}

/// An object inside a line, with its keys in this order.
protocol JSONObject: Encodable {
  var fields: [(String, any Encodable)] { get }
}

extension CGRect: JSONObject {
  var fields: [(String, any Encodable)] {
    [("x", minX), ("y", minY), ("width", width), ("height", height)].map { ($0, ($1 * 100).rounded() / 100) }
  }
}

extension Ring: JSONObject {
  var fields: [(String, any Encodable)] { CGRect(x: x, y: y, width: width, height: height).fields }
}
