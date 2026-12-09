import Foundation

/// One markdown document discovered in a workspace folder.
public struct WorkspaceDocument: Identifiable, Sendable, Equatable {
    public enum Role: String, Sendable, Equatable {
        /// A task file the app reads and edits surgically.
        case tasks
        /// A Tasks-plugin dashboard or other query-only file. Never edited.
        case dashboard
    }

    /// Path relative to the workspace root (for example
    /// `Ev/02_Tadilat.md`), unique within a workspace.
    public let id: String
    public let url: URL
    /// Frontmatter `title`, or the file name without its extension.
    public let title: String
    public let role: Role
    public let category: String?
    public let domain: String?
    /// Optional `order` frontmatter used to order the file switcher.
    public let order: Int?
    /// Open, non-placeholder tasks at scan time. Shown in the file switcher.
    public let openTaskCount: Int

    public init(
        id: String,
        url: URL,
        title: String,
        role: Role,
        category: String? = nil,
        domain: String? = nil,
        order: Int? = nil,
        openTaskCount: Int = 0
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.role = role
        self.category = category
        self.domain = domain
        self.order = order
        self.openTaskCount = openTaskCount
    }

    public var fileName: String { url.lastPathComponent }

    public var isEditable: Bool { role == .tasks }
}

/// The markdown files found in one folder.
public struct Workspace: Sendable, Equatable {
    public let rootURL: URL
    /// Editable task documents first, then dashboards, each in display order.
    public let documents: [WorkspaceDocument]

    public init(rootURL: URL, documents: [WorkspaceDocument]) {
        self.rootURL = rootURL
        self.documents = documents
    }

    public var taskDocuments: [WorkspaceDocument] {
        documents.filter { $0.role == .tasks }
    }

    public var dashboardDocuments: [WorkspaceDocument] {
        documents.filter { $0.role == .dashboard }
    }

    /// True when the folder has no editable task file yet.
    public var isEmpty: Bool {
        taskDocuments.isEmpty
    }

    public func document(withID id: String) -> WorkspaceDocument? {
        documents.first { $0.id == id }
    }
}

/// Discovers the todo lists inside a workspace folder.
///
/// A file is a list only when its frontmatter says `type: todo-list`. Project
/// checklists, meeting notes, dashboards and archive folders are never listed,
/// so the app cannot write into them by accident. Discovery walks
/// subfolders except the archive and other known non-content directories.
public enum WorkspaceScanner {
    /// The only frontmatter type that opts a file into the app.
    public static let listType = "todo-list"
    /// Recognised so the dashboard is never mistaken for a list. Dashboards
    /// are never editable.
    public static let dashboardTypes: Set<String> = ["tasks-dashboard", "dashboard"]
    public static let markdownExtensions: Set<String> = ["md", "markdown", "mdown"]

    /// Archive folders are skipped: the app treats them as read-only and does
    /// not even list them.
    public static let excludedDirectoryNames: Set<String> = [
        "archive",
        ".obsidian", ".trash", ".git", ".build", "deriveddata", "node_modules",
    ]

    public static let maximumDepth = 4
    public static let maximumFiles = 500
    /// Files larger than this are skipped instead of loaded into memory.
    public static let maximumFileSize = 4 * 1024 * 1024

    public static func scan(_ root: URL, fileManager: FileManager = .default) throws -> Workspace {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            throw TodoBarError.workspaceUnreadable(root.path)
        }

        var documents: [WorkspaceDocument] = []
        try collect(
            in: root,
            root: root,
            depth: 0,
            fileManager: fileManager,
            documents: &documents
        )
        documents.sort(by: orderedBefore)
        return Workspace(rootURL: root, documents: documents)
    }

    private static func collect(
        in directory: URL,
        root: URL,
        depth: Int,
        fileManager: FileManager,
        documents: inout [WorkspaceDocument]
    ) throws {
        guard depth <= maximumDepth, documents.count < maximumFiles else { return }

        let entries: [URL]
        do {
            entries = try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )
        } catch {
            // An unreadable subfolder must not break the whole workspace.
            if depth == 0 {
                throw TodoBarError.workspaceUnreadable(directory.lastPathComponent)
            }
            return
        }

        for url in entries {
            if documents.count >= maximumFiles { return }

            let values = try? url.resourceValues(
                forKeys: [.isDirectoryKey, .isRegularFileKey, .fileSizeKey]
            )

            if values?.isDirectory == true {
                let name = url.lastPathComponent.lowercased()
                guard !excludedDirectoryNames.contains(name) else { continue }
                try collect(
                    in: url,
                    root: root,
                    depth: depth + 1,
                    fileManager: fileManager,
                    documents: &documents
                )
                if documents.count >= maximumFiles { return }
                continue
            }

            guard values?.isRegularFile == true,
                  markdownExtensions.contains(url.pathExtension.lowercased())
            else { continue }
            if let size = values?.fileSize, size > maximumFileSize { continue }
            guard let text = try? TaskFileStore.readText(at: url) else { continue }

            let frontmatter = Frontmatter(text: text)
            guard let declaredType = frontmatter?["type"]?.lowercased() else { continue }

            let role: WorkspaceDocument.Role
            if declaredType == listType {
                role = .tasks
            } else if dashboardTypes.contains(declaredType) {
                role = .dashboard
            } else {
                continue
            }

            let document = MarkdownDocument(text: text)
            let openTaskCount = document.tasks.filter {
                $0.categoryLineIndex != nil && !$0.isBlank && !$0.status.isCompleted
            }.count
            let relativeID = relativePath(of: url, from: root)
            let title = frontmatter?["title"]?.trimmingCharacters(in: .whitespaces)
                .nilIfEmpty
                ?? url.deletingPathExtension().lastPathComponent

            documents.append(
                WorkspaceDocument(
                    id: relativeID,
                    url: url,
                    title: title,
                    role: role,
                    category: frontmatter?["category"],
                    domain: frontmatter?["domain"],
                    order: frontmatter?["order"].flatMap(Int.init),
                    openTaskCount: openTaskCount
                )
            )
        }
    }

    private static func relativePath(of url: URL, from root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath) else { return url.lastPathComponent }
        var relative = String(path.dropFirst(rootPath.count))
        while relative.hasPrefix("/") {
            relative.removeFirst()
        }
        return relative.isEmpty ? url.lastPathComponent : relative
    }

    /// Task documents first, then dashboards; `order` frontmatter wins over
    /// file names, which fall back to Finder-style natural ordering.
    private static func orderedBefore(_ lhs: WorkspaceDocument, _ rhs: WorkspaceDocument) -> Bool {
        if lhs.role != rhs.role {
            return lhs.role == .tasks
        }
        let lhsOrder = lhs.order ?? Int.max
        let rhsOrder = rhs.order ?? Int.max
        if lhsOrder != rhsOrder {
            return lhsOrder < rhsOrder
        }
        let comparison = lhs.fileName.localizedStandardCompare(rhs.fileName)
        if comparison != .orderedSame {
            return comparison == .orderedAscending
        }
        return lhs.id < rhs.id
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
