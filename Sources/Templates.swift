// Templates – the ready-made Gklets offered in the "New Gklet" dialog.
//
// There is no separate list to maintain: the templates are the entries of the bundled
// example config (Defaults/config.json), both the active and the commented-out ones.
// Every entry starts with a line "// ── Gklet: name – description" and ends with a line
// holding only "}". Add an entry there and it shows up in the dialog.

import Foundation

struct GkletTemplate {
    let name: String
    let summary: String
    let object: String         // the entry as written in the config, from "{" to "}", without outer indentation
    let config: GkletConfig

    var isImage: Bool { config.type == "image" }
    /// What the user edits in the dialog: the command, or the path/URL of the picture.
    var source: String { (isImage ? config.path : config.command) ?? "" }

    /// Templates of the example config inside the app, in the order of that file.
    static func bundled() -> [GkletTemplate] {
        guard let url = Bundle.main.url(forResource: "config", withExtension: "json"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text.replacingOccurrences(of: "{{SCRIPTS}}", with: Paths.scripts.path))
    }

    static func parse(_ text: String) -> [GkletTemplate] {
        let marker = "// ── Gklet: "
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        var result: [GkletTemplate] = []
        var header: (name: String, summary: String)?
        var body: [String] = []

        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(marker) {
                let parts = line.dropFirst(marker.count).components(separatedBy: " – ")
                header = (parts[0], parts.dropFirst().joined(separator: " – "))
                body = []
                continue
            }
            guard let h = header else { continue }
            // drop the four columns of indentation and, for commented-out entries, the "// "
            var s = raw.hasPrefix("    ") ? String(raw.dropFirst(4)) : line
            if s.hasPrefix("// ") { s = String(s.dropFirst(3)) }
            body.append(s)
            guard s == "}" || s == "}," else { continue }
            body[body.count - 1] = "}"
            let object = body.joined(separator: "\n")
            if let config = try? decoder.decode(GkletConfig.self, from: Data(object.utf8)) {
                result.append(GkletTemplate(name: h.name, summary: h.summary, object: object, config: config))
            }
            header = nil
        }
        return result
    }
}
