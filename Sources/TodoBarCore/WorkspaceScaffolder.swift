import Foundation

public struct WorkspaceScaffoldResult: Sendable, Equatable {
    public let rootURL: URL
    public let created: [URL]
    public let skipped: [URL]

    public init(rootURL: URL, created: [URL], skipped: [URL]) {
        self.rootURL = rootURL
        self.created = created
        self.skipped = skipped
    }

    public var isEmpty: Bool { created.isEmpty }
}

/// Creates a generic starter todo structure in a folder.
///
/// Scaffolding is strictly additive: it creates only the files that do not
/// exist yet and never rewrites, renames or normalises an existing file. If the
/// user points TodoBar at a folder that already has its own structure, nothing
/// here runs.
public enum WorkspaceScaffolder {
    public static let fileNames = [
        "🏠 Personal Tasks.md",
        "🏢 Work Tasks.md",
        "📋 Task Dashboard.md",
    ]

    @discardableResult
    public static func scaffold(
        in root: URL,
        today: String = TaskDate.todayString(),
        folderLabel: String? = nil,
        fileManager: FileManager = .default
    ) throws -> WorkspaceScaffoldResult {
        if !fileManager.fileExists(atPath: root.path) {
            do {
                try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
            } catch {
                throw TodoBarError.writeFailed(error.localizedDescription)
            }
        }

        let label = folderLabel ?? root.lastPathComponent
        let files: [(name: String, text: String)] = [
            (fileNames[0], personalText(today: today)),
            (fileNames[1], workText(today: today)),
            (fileNames[2], dashboardText(today: today, folderLabel: label)),
        ]

        var created: [URL] = []
        var skipped: [URL] = []
        for file in files {
            let url = root.appendingPathComponent(file.name)
            guard !fileManager.fileExists(atPath: url.path) else {
                skipped.append(url)
                continue
            }
            do {
                try Data(file.text.utf8).write(to: url, options: .withoutOverwriting)
                created.append(url)
            } catch {
                throw TodoBarError.writeFailed(error.localizedDescription)
            }
        }

        return WorkspaceScaffoldResult(rootURL: root, created: created, skipped: skipped)
    }

    // MARK: - Templates

    public static func personalText(today: String) -> String {
        """
        ---
        title: "Personal Tasks"
        type: todo-list
        domain: personal
        created: \(today)
        updated: \(today)
        ---

        # 🏠 Personal Tasks

        > Format: `- [ ] Task 📅 YYYY-MM-DD ⏫`

        ## ⚡ Focus

        ## 🏡 Home & Errands

        ## 💰 Finance & Admin

        ## 🫀 Health

        ## 📚 Reading & Learning

        ## 🎯 Long Term

        """
    }

    public static func workText(today: String) -> String {
        """
        ---
        title: "Work Tasks"
        type: todo-list
        domain: work
        created: \(today)
        updated: \(today)
        ---

        # 🏢 Work Tasks

        > Format: `- [ ] Task 📅 YYYY-MM-DD ⏫`

        ## ⚡ Focus

        ## 🤖 Projects

        ## 👥 Team & Leadership

        ## 📩 HR & Process

        ## 📦 Backlog

        """
    }

    public static func dashboardText(today: String, folderLabel: String) -> String {
        let folder = folderLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let lists = folder.isEmpty ? "" : "\npath includes \(folder)"
        let workPath = folder.isEmpty ? "" : "\npath includes \(folder)/\(fileNames[1])"
        let personalPath = folder.isEmpty ? "" : "\npath includes \(folder)/\(fileNames[0])"
        let scope = "not done\(lists)"

        return """
        ---
        title: "Task Dashboard"
        type: tasks-dashboard
        domain: personal
        created: \(today)
        updated: \(today)
        ---

        # 📋 Task Dashboard

        > Tasks live in the list files. Project checklists stay in their own notes.

        ---

        ## 🚨 Overdue
        ```tasks
        \(scope)
        due before today
        sort by due
        ```

        ## ☀️ Today
        ```tasks
        \(scope)
        due today
        sort by priority
        ```

        ## ⚡ Focus
        ```tasks
        \(scope)
        heading includes Focus
        sort by priority
        group by filename
        ```

        ## 🗓️ Next 7 days
        ```tasks
        \(scope)
        due after today
        due before in 8 days
        sort by due
        group by filename
        ```

        ---

        ## 🏢 Work — all open
        ```tasks
        not done\(workPath)
        group by heading
        sort by priority
        ```

        ## 🏠 Personal — all open
        ```tasks
        not done\(personalPath)
        group by heading
        sort by priority
        ```

        ---

        ## ✅ Done today
        ```tasks
        done today\(lists)
        ```

        """
    }
}
