import Foundation

/// A leading YAML frontmatter block reduced to its top-level scalar fields.
///
/// Only `key: value` lines are interpreted. Nested maps, lists, block scalars
/// and comments are left alone; the file itself is never rewritten from this
/// model. This is enough to answer the workspace questions todo-bar has
/// (`type`, `title`, `category`, `domain`, `order`).
public struct Frontmatter: Sendable, Equatable {
    public let fields: [String: String]

    public init(fields: [String: String] = [:]) {
        self.fields = fields
    }

    /// Keys are case-insensitive and trimmed. Missing keys return nil.
    public subscript(_ key: String) -> String? {
        fields[key.lowercased()]
    }

    /// Returns nil when the text does not start with a closed `---` block.
    /// An unclosed block is not frontmatter, matching `MarkdownDocument`.
    public init?(text: String) {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        guard let first = lines.first?.trimmingCharacters(in: .whitespaces), first == "---" else {
            return nil
        }

        var closingIndex: Int?
        for index in lines.indices.dropFirst() {
            let line = lines[index].trimmingCharacters(in: .whitespaces)
            if line == "---" || line == "..." {
                closingIndex = index
                break
            }
        }
        guard let closingIndex else { return nil }

        var fields: [String: String] = [:]
        for line in lines[1..<closingIndex] {
            // Only top-level keys: indented lines belong to a nested map/list.
            guard let firstCharacter = line.first,
                  firstCharacter != " ",
                  firstCharacter != "\t"
            else { continue }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let rawKey = line[..<colon].trimmingCharacters(in: .whitespaces)
            guard !rawKey.isEmpty,
                  rawKey.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil
            else { continue }

            var value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if value.count >= 2,
               let firstCharacter = value.first,
               let lastCharacter = value.last,
               (firstCharacter == "\"" && lastCharacter == "\"")
                || (firstCharacter == "'" && lastCharacter == "'")
            {
                value = String(value.dropFirst().dropLast())
            }
            guard !value.isEmpty else { continue }

            let key = rawKey.lowercased()
            if fields[key] == nil {
                fields[key] = value
            }
        }

        self.init(fields: fields)
    }
}
