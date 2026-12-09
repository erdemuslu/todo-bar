import Foundation

/// Date helpers shared by the app and the writer. The markdown contract uses
/// plain local-time `YYYY-MM-DD` dates.
public enum TaskDate {
    public static func todayString(
        now: Date = Date(),
        calendar: Calendar = .current,
        timeZone: TimeZone = .current
    ) -> String {
        var calendar = calendar
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.year, .month, .day], from: now)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// ISO `YYYY-MM-DD` strings compare correctly as strings.
    public static func kind(of dateString: String, today: String) -> DueKind {
        if dateString < today { return .overdue }
        if dateString == today { return .today }
        return .upcoming
    }

    public enum DueKind: Sendable, Equatable {
        case overdue
        case today
        case upcoming
    }
}
