import Foundation

/// The checkbox state of a task line.
///
/// The markdown contract recognises four status characters. Anything else is
/// rendered but not writable, so user data is never destroyed by a toggle.
public enum TaskStatus: Sendable, Equatable, Hashable {
    case todo
    case done
    case inProgress
    case cancelled
    case unknown(Character)

    public init(character: Character) {
        switch character {
        case " ": self = .todo
        case "x", "X": self = .done
        case "/": self = .inProgress
        case "-": self = .cancelled
        default: self = .unknown(character)
        }
    }

    /// The character this status is written with. Unknown statuses keep theirs.
    public var character: Character {
        switch self {
        case .todo: return " "
        case .done: return "x"
        case .inProgress: return "/"
        case .cancelled: return "-"
        case .unknown(let character): return character
        }
    }

    /// Done and cancelled tasks are collected under "Tamamlananlar".
    public var isCompleted: Bool {
        self == .done || self == .cancelled
    }

    /// Todo, done and cancelled accept writes: complete/reopen and
    /// cancel/un-cancel. In-progress and unknown statuses are read-only.
    public var isWritable: Bool {
        switch self {
        case .todo, .done, .cancelled: return true
        case .inProgress, .unknown: return false
        }
    }
}

/// A status the app is allowed to write. `inProgress` is intentionally absent:
/// it is set by people or agents, never by the app.
public enum TaskTargetStatus: Sendable, Equatable {
    case todo
    case done
    case cancelled

    public var character: Character {
        switch self {
        case .todo: return " "
        case .done: return "x"
        case .cancelled: return "-"
        }
    }
}

/// Priority emoji understood by the parser. Highest to lowest.
public enum TaskPriority: String, Sendable, Equatable, CaseIterable {
    case highest
    case high
    case medium
    case low
    case lowest

    public init?(emoji: Character) {
        switch emoji {
        case "🔺": self = .highest
        case "⏫": self = .high
        case "🔼": self = .medium
        case "🔽": self = .low
        case "⏬": self = .lowest
        default: return nil
        }
    }

    public var emoji: Character {
        switch self {
        case .highest: return "🔺"
        case .high: return "⏫"
        case .medium: return "🔼"
        case .low: return "🔽"
        case .lowest: return "⏬"
        }
    }
}
