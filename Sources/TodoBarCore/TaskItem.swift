import Foundation

/// A task line parsed from the document.
public struct TaskItem: Identifiable, Sendable, Equatable {
    /// Zero-based line index in the document.
    public let lineIndex: Int
    /// The exact original line text. Writes locate the line by this string.
    public let originalLine: String
    public let indent: String
    public let bullet: Character
    public let status: TaskStatus
    public let body: String
    public let metadata: TaskMetadata
    public let title: String
    /// Line index of the owning `##` heading; nil when the task appears before
    /// the first heading. Those lines are invalid per the todo contract and are
    /// hidden by the UI.
    public let categoryLineIndex: Int?
    public let categoryTitle: String?

    public var id: String {
        "\(lineIndex)|\(originalLine)"
    }

    public var isWritable: Bool {
        status.isWritable
    }

    /// A placeholder line such as `- [ ] ` with no body at all. Hand-written
    /// vault files use these to pre-create sections; the popover hides them
    /// because there is nothing to show or toggle, but they are never removed
    /// from the file.
    public var isBlank: Bool {
        body.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// A level-2 heading in document order.
public struct TaskCategory: Identifiable, Sendable, Equatable {
    public let title: String
    public let lineIndex: Int

    public var id: Int { lineIndex }
}

/// Tasks grouped under one heading (or the synthetic bucket).
public struct TaskSection: Identifiable, Sendable, Equatable {
    public let title: String
    /// nil for tasks before the first heading (hidden by the UI).
    public let categoryLineIndex: Int?
    public let tasks: [TaskItem]

    public var id: String {
        if let categoryLineIndex {
            return "heading:\(categoryLineIndex)"
        }
        return "synthetic"
    }
}
