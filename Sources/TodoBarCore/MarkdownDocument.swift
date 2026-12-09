import Foundation

/// A markdown task document. Parsing never mutates the text; every write is
/// computed as a new full string in which only the described lines changed.
public struct MarkdownDocument: Sendable, Equatable {
    /// The exact source text this document was parsed from.
    public let text: String
    /// `"\n"` or `"\r\n"`, detected from the source and reused for writes.
    public let lineEnding: String
    public let hasTrailingNewline: Bool
    /// Source lines without terminators.
    public let lines: [String]
    /// Line range of a leading frontmatter block, including both `---` fences.
    public let frontmatterLineRange: Range<Int>?
    /// Line ranges of fenced code blocks (including fences).
    public let fencedCodeLineRanges: [Range<Int>]
    public let categories: [TaskCategory]
    public let tasks: [TaskItem]

    public init(text: String) {
        self.text = text

        let lineEnding = text.contains("\r\n") ? "\r\n" : "\n"
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var lines: [String]
        if normalized.isEmpty {
            lines = []
        } else {
            lines = normalized.components(separatedBy: "\n")
        }
        let hasTrailingNewline = normalized.hasSuffix("\n")
        if hasTrailingNewline, !lines.isEmpty {
            lines.removeLast()
        }

        self.lineEnding = lineEnding
        self.hasTrailingNewline = hasTrailingNewline
        self.lines = lines

        let frontmatter = Self.scanFrontmatter(lines)
        let fenced = Self.scanFencedCode(lines, frontmatter: frontmatter)
        self.frontmatterLineRange = frontmatter
        self.fencedCodeLineRanges = fenced

        var ignored: Set<Int> = []
        if let frontmatter {
            ignored.formUnion(frontmatter)
        }
        for range in fenced {
            ignored.formUnion(range)
        }

        var categories: [TaskCategory] = []
        var tasks: [TaskItem] = []
        var currentCategory: TaskCategory?

        for index in lines.indices where !ignored.contains(index) {
            let line = lines[index]
            if let title = Self.headingTitle(line) {
                let category = TaskCategory(title: title, lineIndex: index)
                categories.append(category)
                currentCategory = category
                continue
            }
            guard let parsed = ParsedTaskLine.parse(line) else { continue }
            let (metadata, title) = TaskMetadataParser.parse(body: parsed.body)
            tasks.append(
                TaskItem(
                    lineIndex: index,
                    originalLine: line,
                    indent: parsed.indent,
                    bullet: parsed.bullet,
                    status: TaskStatus(character: parsed.statusCharacter),
                    body: parsed.body,
                    metadata: metadata,
                    title: title,
                    categoryLineIndex: currentCategory?.lineIndex,
                    categoryTitle: currentCategory?.title
                )
            )
        }

        self.categories = categories
        self.tasks = tasks
    }

    // MARK: - Derived values

    /// Task sections in document order. Tasks before the first heading come
    /// first in a synthetic bucket; the popover hides them because the todo
    /// contract treats them as invalid.
    public var sections: [TaskSection] {
        var result: [TaskSection] = []
        let synthetic = tasks.filter { $0.categoryLineIndex == nil }
        if !synthetic.isEmpty {
            result.append(TaskSection(title: "Kategorisiz", categoryLineIndex: nil, tasks: synthetic))
        }
        for category in categories {
            let categoryTasks = tasks.filter { $0.categoryLineIndex == category.lineIndex }
            if !categoryTasks.isEmpty {
                result.append(
                    TaskSection(
                        title: category.title,
                        categoryLineIndex: category.lineIndex,
                        tasks: categoryTasks
                    )
                )
            }
        }
        return result
    }

    /// Unique heading titles in document order.
    public var categoryTitles: [String] {
        var seen: Set<String> = []
        var titles: [String] = []
        for category in categories where !seen.contains(category.title) {
            seen.insert(category.title)
            titles.append(category.title)
        }
        return titles
    }

    public var hasSyntheticCategory: Bool {
        tasks.contains { $0.categoryLineIndex == nil }
    }

    public var completedTasks: [TaskItem] {
        tasks.filter { $0.status.isCompleted }
    }

    public var openTasks: [TaskItem] {
        tasks.filter { !$0.status.isCompleted }
    }

    public var isEmpty: Bool {
        tasks.isEmpty
    }

    // MARK: - Surgical writes

    /// Completes (`true`) or reopens (`false`) a task, rebuilding only that
    /// line. Reopening also clears a cancellation marker. Fails without a
    /// result when the line is ambiguous or missing.
    public func textBySettingCompleted(originalLine: String, completed: Bool, today: String) throws -> String {
        try textBySettingStatus(completed ? .done : .todo, originalLine: originalLine, today: today)
    }

    /// Writes `[ ]`, `[x]` or `[-]` to a task line, keeping the rest of the
    /// line byte-identical apart from the status date token.
    public func textBySettingStatus(
        _ target: TaskTargetStatus,
        originalLine: String,
        today: String
    ) throws -> String {
        let task = try uniqueTask(originalLine: originalLine)
        guard task.status.isWritable else { throw TodoBarError.readOnlyTask }
        guard let parsed = ParsedTaskLine.parse(originalLine) else { throw TodoBarError.taskNotFound }

        var body = TaskMetadataParser.removingStatusDates(from: parsed.body)
        while body.last == " " || body.last == "\t" {
            body.removeLast()
        }

        switch target {
        case .todo:
            break
        case .done:
            if !body.isEmpty { body += " " }
            body += "✅ \(today)"
        case .cancelled:
            if !body.isEmpty { body += " " }
            body += "❌ \(today)"
        }

        let newLine = parsed.line(statusCharacter: target.character, body: body)
        return textByReplacingLine(at: task.lineIndex, with: newLine, originalLine: originalLine)
    }

    /// Removes exactly the task's line.
    public func textByDeleting(originalLine: String) throws -> String {
        let task = try uniqueTask(originalLine: originalLine)
        var newLines = lines
        newLines.remove(at: task.lineIndex)
        return serialize(newLines)
    }

    /// Adds `- [ ] <text>` after the last task of `category`, or right after
    /// its heading. When the heading does not exist, a blank line and the new
    /// heading are appended at the end of the file.
    ///
    /// A category is mandatory: the todo contract treats tasks before the
    /// first `##` heading as invalid, so there is no "no category" target.
    public func textByAddingTask(_ rawText: String, category: String?) throws -> String {
        let taskText = Self.singleLine(rawText)
        guard !taskText.isEmpty else { throw TodoBarError.emptyTaskText }

        var newLines = lines
        let taskLine = "- [ ] \(taskText)"
        let requestedCategory = category.map(Self.singleLine) ?? ""
        guard !requestedCategory.isEmpty else { throw TodoBarError.categoryRequired }

        if let existing = categories.first(where: { $0.title == requestedCategory }) {
            let categoryTasks = tasks.filter { $0.categoryLineIndex == existing.lineIndex }
            let insertIndex = categoryTasks.last.map { $0.lineIndex + 1 } ?? existing.lineIndex + 1
            newLines.insert(taskLine, at: insertIndex)
        } else {
            var heading = requestedCategory
            while heading.hasPrefix("#") {
                heading.removeFirst()
            }
            heading = heading.trimmingCharacters(in: .whitespaces)
            guard !heading.isEmpty else { throw TodoBarError.emptyCategoryName }
            if let last = newLines.last, !last.trimmingCharacters(in: .whitespaces).isEmpty {
                newLines.append("")
            }
            newLines.append("## \(heading)")
            newLines.append(taskLine)
        }

        return serialize(newLines)
    }

    // MARK: - Internals

    private func uniqueTask(originalLine: String) throws -> TaskItem {
        let matches = tasks.filter { $0.originalLine == originalLine }
        guard let first = matches.first else { throw TodoBarError.taskNotFound }
        guard matches.count == 1 else { throw TodoBarError.duplicateTaskLines(count: matches.count) }
        guard lines.indices.contains(first.lineIndex), lines[first.lineIndex] == originalLine else {
            throw TodoBarError.taskNotFound
        }
        return first
    }

    private func textByReplacingLine(at index: Int, with newLine: String, originalLine: String) -> String {
        var newLines = lines
        newLines[index] = newLine
        return serialize(newLines)
    }

    private func serialize(_ newLines: [String]) -> String {
        guard !newLines.isEmpty else { return "" }
        let joined = newLines.joined(separator: lineEnding)
        return hasTrailingNewline ? joined + lineEnding : joined
    }

    private static func singleLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    /// A leading `---` … `---` block. Unclosed blocks are not frontmatter.
    private static func scanFrontmatter(_ lines: [String]) -> Range<Int>? {
        guard let first = lines.first, trimmed(first) == "---" else { return nil }
        for index in 1..<lines.count where trimmed(lines[index]) == "---" || trimmed(lines[index]) == "..." {
            return 0..<(index + 1)
        }
        return nil
    }

    /// Fenced code blocks delimited by ``` or ~~~. The closing fence must use
    /// the same character and be at least as long as the opening fence.
    private static func scanFencedCode(_ lines: [String], frontmatter: Range<Int>?) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var openCharacter: Character?
        var openLength = 0
        var openIndex = 0

        for index in lines.indices {
            if let frontmatter, frontmatter.contains(index) { continue }
            let line = trimmed(lines[index])
            if let character = openCharacter {
                let run = line.prefix { $0 == character }.count
                if run >= openLength, run == line.count {
                    result.append(openIndex..<(index + 1))
                    openCharacter = nil
                }
            } else {
                guard let first = line.first, first == "`" || first == "~" else { continue }
                let run = line.prefix { $0 == first }.count
                guard run >= 3 else { continue }
                openCharacter = first
                openLength = run
                openIndex = index
            }
        }

        if openCharacter != nil {
            result.append(openIndex..<lines.count)
        }
        return result
    }

    /// A level-2 heading. `#`, `###` and deeper are ignored for grouping.
    private static func headingTitle(_ line: String) -> String? {
        var index = line.startIndex
        var leadingSpaces = 0
        while index < line.endIndex, line[index] == " " {
            index = line.index(after: index)
            leadingSpaces += 1
        }
        guard leadingSpaces <= 3, index < line.endIndex else { return nil }
        let rest = line[index...]
        guard rest.hasPrefix("## ") else { return nil }
        let title = rest.dropFirst(3).trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }

    private static func trimmed(_ line: String) -> String {
        line.trimmingCharacters(in: .whitespaces)
    }
}
