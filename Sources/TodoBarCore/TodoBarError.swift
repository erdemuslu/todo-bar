import Foundation

/// Errors surfaced to the popover. English is the base language; `tr.lproj`
/// carries the Turkish copy.
public enum TodoBarError: Error, Equatable, LocalizedError {
    case taskNotFound
    case duplicateTaskLines(count: Int)
    case readOnlyTask
    case emptyTaskText
    case emptyCategoryName
    case categoryRequired
    case fileMissing
    case notUTF8
    case workspaceUnreadable(String)
    case readFailed(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .taskNotFound:
            return L10n.string("Task not found in the file; it may have been changed externally.")
        case .duplicateTaskLines:
            return L10n.string("Multiple tasks share the same text.")
        case .readOnlyTask:
            return L10n.string("This task is read-only (in progress or unknown).")
        case .emptyTaskText:
            return L10n.string("Task text cannot be empty.")
        case .emptyCategoryName:
            return L10n.string("Category name cannot be empty.")
        case .categoryRequired:
            return L10n.string("Choose a category to add the task.")
        case .fileMissing:
            return L10n.string("The file was not found. It may have been moved or deleted.")
        case .notUTF8:
            return L10n.string("The file is not valid UTF-8.")
        case .workspaceUnreadable(let path):
            return String(format: L10n.string("The folder could not be read: %@"), path)
        case .readFailed(let message):
            return String(format: L10n.string("The file could not be read: %@"), message)
        case .writeFailed(let message):
            return String(format: L10n.string("The file could not be written: %@"), message)
        }
    }
}
