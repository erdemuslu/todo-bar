import Foundation

/// Metadata parsed out of a task body for display only. The body itself is
/// always preserved verbatim in `TaskItem.originalLine`.
public struct TaskMetadata: Sendable, Equatable {
    public var due: String?
    public var scheduled: String?
    public var start: String?
    public var doneDate: String?
    public var cancelledDate: String?
    public var recurrence: String?
    public var priority: TaskPriority?
    public var tags: [String]
    public var wikilinks: [String]

    public init(
        due: String? = nil,
        scheduled: String? = nil,
        start: String? = nil,
        doneDate: String? = nil,
        cancelledDate: String? = nil,
        recurrence: String? = nil,
        priority: TaskPriority? = nil,
        tags: [String] = [],
        wikilinks: [String] = []
    ) {
        self.due = due
        self.scheduled = scheduled
        self.start = start
        self.doneDate = doneDate
        self.cancelledDate = cancelledDate
        self.recurrence = recurrence
        self.priority = priority
        self.tags = tags
        self.wikilinks = wikilinks
    }
}

public struct TaskMetadataParser: Sendable {
    private nonisolated(unsafe) static let datePattern = try! Regex(#"[📅⏳🛫✅❌][ \t]*\d{4}-\d{2}-\d{2}"#)
    private nonisolated(unsafe) static let priorityPattern = try! Regex(#"[🔺⏫🔼🔽⏬]"#)
    private nonisolated(unsafe) static let tagPattern = try! Regex(#"(?:^|[ \t])#[\p{L}\p{N}_/\-]+"#)
    private nonisolated(unsafe) static let wikilinkPattern = try! Regex(#"\[\[[^\[\]]+\]\]"#)
    private nonisolated(unsafe) static let recurrencePattern = try! Regex(#"🔁"#)

    /// Strips `✅ YYYY-MM-DD` and `❌ YYYY-MM-DD` tokens (with the whitespace
    /// before them) from a body. Used by the writer, not by display code.
    static func removingStatusDates(from body: String) -> String {
        let pattern = try! Regex(#"[ \t]*[✅❌][ \t]*\d{4}-\d{2}-\d{2}"#)
        let ranges = body.matches(of: pattern).map(\.range)
        guard !ranges.isEmpty else { return body }
        var result = ""
        var cursor = body.startIndex
        for range in ranges {
            if range.lowerBound > cursor {
                result += body[cursor..<range.lowerBound]
            }
            cursor = range.upperBound
        }
        if cursor < body.endIndex {
            result += body[cursor...]
        }
        return result
    }

    /// Returns display metadata and the visible title (metadata stripped,
    /// whitespace collapsed). Wikilinks stay in the title.
    public static func parse(body: String) -> (metadata: TaskMetadata, title: String) {
        var metadata = TaskMetadata()
        var stripRanges: [Range<String.Index>] = []
        var linkRanges: [Range<String.Index>] = []

        for match in body.matches(of: wikilinkPattern) {
            linkRanges.append(match.range)
        }
        for range in linkRanges {
            let inner = body[body.index(range.lowerBound, offsetBy: 2)..<body.index(range.upperBound, offsetBy: -2)]
            metadata.wikilinks.append(String(inner))
        }

        for match in body.matches(of: datePattern) {
            let token = body[match.range]
            guard let emoji = token.first else { continue }
            let date = token.dropFirst().trimmingCharacters(in: .whitespaces)
            switch emoji {
            case "📅": metadata.due = date
            case "⏳": metadata.scheduled = date
            case "🛫": metadata.start = date
            case "✅": metadata.doneDate = date
            case "❌": metadata.cancelledDate = date
            default: break
            }
            stripRanges.append(match.range)
        }

        for match in body.matches(of: priorityPattern) {
            guard let emoji = body[match.range].first, let priority = TaskPriority(emoji: emoji) else { continue }
            if metadata.priority == nil {
                metadata.priority = priority
            }
            stripRanges.append(match.range)
        }

        for match in body.matches(of: tagPattern) where !linkRanges.contains(where: { $0.overlaps(match.range) }) {
            let token = body[match.range].trimmingCharacters(in: .whitespaces)
            guard token.hasPrefix("#") else { continue }
            metadata.tags.append(String(token.dropFirst()))
            stripRanges.append(match.range)
        }

        // A recurrence rule runs from 🔁 up to the next metadata token or the
        // end of the body.
        var recurrenceRanges: [Range<String.Index>] = []
        for match in body.matches(of: recurrencePattern) {
            let start = match.range.lowerBound
            var end = body.endIndex
            for range in stripRanges where range.lowerBound > start {
                if range.lowerBound < end { end = range.lowerBound }
            }
            for range in linkRanges where range.lowerBound > start {
                if range.lowerBound < end { end = range.lowerBound }
            }
            var rule = body[start..<end].trimmingCharacters(in: .whitespaces)
            if rule == "🔁" { rule = "" }
            if metadata.recurrence == nil, !rule.isEmpty {
                metadata.recurrence = rule
            }
            recurrenceRanges.append(start..<end)
        }
        stripRanges.append(contentsOf: recurrenceRanges)

        let merged = merge(stripRanges)
        var title = ""
        var cursor = body.startIndex
        for range in merged {
            if range.lowerBound > cursor {
                title += body[cursor..<range.lowerBound]
            }
            cursor = range.upperBound
        }
        if cursor < body.endIndex {
            title += body[cursor...]
        }
        title = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")

        return (metadata, title)
    }

    private static func merge(_ ranges: [Range<String.Index>]) -> [Range<String.Index>] {
        let sorted = ranges.sorted { $0.lowerBound < $1.lowerBound }
        var merged: [Range<String.Index>] = []
        for range in sorted {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        return merged
    }
}
