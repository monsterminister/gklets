// ConfigPatcher – changes single values in config.json *as text*, so that comments,
// formatting and key order written by the user are preserved.
//
// The file may be JSON5 (// and /* */ comments, trailing commas, single quotes,
// unquoted keys). Only the structure needed to find "gklets"[i].key is parsed.

import Foundation

struct ConfigPatcher {
    private(set) var bytes: [UInt8]

    init(_ text: String) { bytes = Array(text.utf8) }

    var text: String { String(decoding: bytes, as: UTF8.self) }

    struct Member {
        let key: String
        let keyStart: Int
        let valueStart: Int
        let valueEnd: Int   // exclusive
    }

    // MARK: Public API

    /// Sets `key` of the Gklet at `index` to the JSON literal `json` (e.g. `24`, `"top"`, `true`).
    /// If the key does not exist yet it is inserted, unless `insertIfMissing` is false.
    /// Returns false if the structure could not be understood (caller should fall back).
    mutating func setGkletValue(index: Int, key: String, json: String, insertIfMissing: Bool = true) -> Bool {
        guard let objStart = gkletObjectStart(index: index),
              let obj = members(ofObjectAt: objStart) else { return false }

        if let m = obj.members.first(where: { $0.key == key }) {
            bytes.replaceSubrange(m.valueStart..<m.valueEnd, with: Array(json.utf8))
            return true
        }
        guard insertIfMissing else { return true }

        let entry = "\"\(key)\": \(json)"
        guard let last = obj.members.last, let first = obj.members.first else {
            bytes.insert(contentsOf: Array(entry.utf8), at: obj.close)
            return true
        }
        let indent = indentation(before: first.keyStart)
        let afterLast = skipTrivia(last.valueEnd)
        if afterLast < bytes.count, bytes[afterLast] == UInt8(ascii: ",") {
            // trailing comma style: insert after the comma and keep a trailing comma
            bytes.insert(contentsOf: Array("\n\(indent)\(entry),".utf8), at: afterLast + 1)
        } else {
            bytes.insert(contentsOf: Array(",\n\(indent)\(entry)".utf8), at: last.valueEnd)
        }
        return true
    }

    /// Appends a new Gklet object to the "gklets" list. `fields` are complete
    /// `"key": value` pairs; indentation follows the existing entries.
    mutating func appendGklet(fields: [String]) -> Bool {
        appendGklet(object: "{\n" + fields.map { "  " + $0 }.joined(separator: ",\n") + "\n}")
    }

    /// Appends a Gklet given as text ("{ … }", may contain comments), optionally with a comment
    /// line above it. Every line is indented to match the existing entries.
    mutating func appendGklet(object text: String, comment: String? = nil) -> Bool {
        let root = skipTrivia(0)
        guard let top = members(ofObjectAt: root),
              let list = top.members.first(where: { $0.key == "gklets" }),
              let elements = elements(ofArrayAt: list.valueStart) else { return false }

        let elementIndent = elements.first.map { indentation(before: $0) } ?? "    "
        let object = ((comment.map { ["// " + $0] } ?? []) + text.components(separatedBy: "\n"))
            .joined(separator: "\n" + elementIndent)

        if let last = elements.last, let lastEnd = valueEnd(last) {
            let after = skipTrivia(lastEnd)
            if after < bytes.count, bytes[after] == UInt8(ascii: ",") {
                bytes.insert(contentsOf: Array("\n\(elementIndent)\(object),".utf8), at: after + 1)
            } else {
                bytes.insert(contentsOf: Array(",\n\(elementIndent)\(object)".utf8), at: lastEnd)
            }
        } else {
            bytes.insert(contentsOf: Array("\n\(elementIndent)\(object)\n  ".utf8), at: list.valueStart + 1)
        }
        return true
    }

    // MARK: Structure

    private func gkletObjectStart(index: Int) -> Int? {
        let root = skipTrivia(0)
        guard let top = members(ofObjectAt: root),
              let list = top.members.first(where: { $0.key == "gklets" }),
              let elements = elements(ofArrayAt: list.valueStart),
              index >= 0, index < elements.count,
              bytes[elements[index]] == UInt8(ascii: "{") else { return nil }
        return elements[index]
    }

    func members(ofObjectAt start: Int) -> (members: [Member], close: Int)? {
        guard start < bytes.count, bytes[start] == UInt8(ascii: "{") else { return nil }
        var result: [Member] = []
        var i = skipTrivia(start + 1)
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "}") { return (result, i) }
            let keyStart = i
            let key: String
            if isQuote(bytes[i]) {
                guard let end = stringEnd(i) else { return nil }
                key = String(decoding: bytes[(i + 1)..<(end - 1)], as: UTF8.self)
                i = end
            } else {
                var j = i
                while j < bytes.count, bytes[j] != UInt8(ascii: ":"), !isSpace(bytes[j]) { j += 1 }
                key = String(decoding: bytes[i..<j], as: UTF8.self)
                i = j
            }
            i = skipTrivia(i)
            guard i < bytes.count, bytes[i] == UInt8(ascii: ":") else { return nil }
            i = skipTrivia(i + 1)
            guard let end = valueEnd(i) else { return nil }
            result.append(Member(key: key, keyStart: keyStart, valueStart: i, valueEnd: end))
            i = skipTrivia(end)
            if i < bytes.count, bytes[i] == UInt8(ascii: ",") { i = skipTrivia(i + 1) }
        }
        return nil
    }

    func elements(ofArrayAt start: Int) -> [Int]? {
        guard start < bytes.count, bytes[start] == UInt8(ascii: "[") else { return nil }
        var result: [Int] = []
        var i = skipTrivia(start + 1)
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "]") { return result }
            guard let end = valueEnd(i) else { return nil }
            result.append(i)
            i = skipTrivia(end)
            if i < bytes.count, bytes[i] == UInt8(ascii: ",") { i = skipTrivia(i + 1) }
        }
        return nil
    }

    // MARK: Scanning

    /// Skips whitespace and comments.
    func skipTrivia(_ start: Int) -> Int {
        var i = start
        while i < bytes.count {
            if isSpace(bytes[i]) { i += 1; continue }
            if bytes[i] == UInt8(ascii: "/"), i + 1 < bytes.count {
                if bytes[i + 1] == UInt8(ascii: "/") {
                    while i < bytes.count, bytes[i] != UInt8(ascii: "\n") { i += 1 }
                    continue
                }
                if bytes[i + 1] == UInt8(ascii: "*") {
                    i += 2
                    while i + 1 < bytes.count, !(bytes[i] == UInt8(ascii: "*") && bytes[i + 1] == UInt8(ascii: "/")) { i += 1 }
                    i = min(i + 2, bytes.count)
                    continue
                }
            }
            break
        }
        return i
    }

    /// End (exclusive) of the value starting at `start`.
    func valueEnd(_ start: Int) -> Int? {
        guard start < bytes.count else { return nil }
        let c = bytes[start]
        if isQuote(c) { return stringEnd(start) }
        if c == UInt8(ascii: "{") || c == UInt8(ascii: "[") {
            var depth = 0
            var i = start
            while i < bytes.count {
                let d = bytes[i]
                if isQuote(d) {
                    guard let e = stringEnd(i) else { return nil }
                    i = e
                    continue
                }
                if d == UInt8(ascii: "/"), i + 1 < bytes.count,
                   bytes[i + 1] == UInt8(ascii: "/") || bytes[i + 1] == UInt8(ascii: "*") {
                    i = skipTrivia(i)
                    continue
                }
                if d == UInt8(ascii: "{") || d == UInt8(ascii: "[") { depth += 1 }
                if d == UInt8(ascii: "}") || d == UInt8(ascii: "]") {
                    depth -= 1
                    if depth == 0 { return i + 1 }
                }
                i += 1
            }
            return nil
        }
        // number, true, false, null
        var i = start
        let stops: Set<UInt8> = [UInt8(ascii: ","), UInt8(ascii: "}"), UInt8(ascii: "]"), UInt8(ascii: "/")]
        while i < bytes.count, !stops.contains(bytes[i]), !isSpace(bytes[i]) { i += 1 }
        return i > start ? i : nil
    }

    private func stringEnd(_ start: Int) -> Int? {
        let quote = bytes[start]
        var i = start + 1
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "\\") { i += 2; continue }
            if bytes[i] == quote { return i + 1 }
            i += 1
        }
        return nil
    }

    private func indentation(before pos: Int) -> String {
        var i = pos
        while i > 0, bytes[i - 1] == UInt8(ascii: " ") || bytes[i - 1] == UInt8(ascii: "\t") { i -= 1 }
        // only use it if the key starts its own line
        if i == 0 || bytes[i - 1] == UInt8(ascii: "\n") {
            return String(decoding: bytes[i..<pos], as: UTF8.self)
        }
        return "      "
    }

    private func isSpace(_ c: UInt8) -> Bool { c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D }
    private func isQuote(_ c: UInt8) -> Bool { c == UInt8(ascii: "\"") || c == UInt8(ascii: "'") }
}

/// JSON literals for patching.
enum JSONLiteral {
    static func number(_ v: Double) -> String {
        v == v.rounded() && abs(v) < 1e15 ? String(Int(v)) : String(v)
    }
    static func string(_ s: String) -> String {
        let data = (try? JSONEncoder().encode(s)) ?? Data("\"\"".utf8)
        return String(decoding: data, as: UTF8.self)
    }
    static func bool(_ b: Bool) -> String { b ? "true" : "false" }
}
