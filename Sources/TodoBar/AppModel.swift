import AppKit
import Foundation
import TodoBarCore
import UniformTypeIdentifiers

/// Owns the selected workspace folder, its task documents, the visible
/// document snapshot, bookmarks, and the directory watcher.
@MainActor
final class AppModel: ObservableObject {
    enum State: Equatable {
        /// Nothing selected yet.
        case needsWorkspace
        /// A folder is selected but has no task document (scaffold offer).
        case needsScaffold
        /// The folder or the selected file is missing/unreadable.
        case unavailable
        case ready
    }

    @Published private(set) var state: State = .needsWorkspace
    @Published private(set) var workspace: Workspace?
    @Published private(set) var selectedDocument: WorkspaceDocument?
    @Published private(set) var document: MarkdownDocument?
    @Published private(set) var displayName = ""
    @Published private(set) var lastKnownPath = ""
    @Published private(set) var stateDetail: String?
    @Published var errorMessage: String?
    @Published var noticeMessage: String?

    private struct FileStamp: Equatable {
        let modified: Date?
        let size: Int?
        let inode: UInt64?
    }

    private let defaults: UserDefaults
    private let bookmarkKey = "todoBar.workspaceBookmark"
    private let legacyBookmarkKey = "todoBar.fileBookmark"
    private let selectionKey = "todoBar.selectedDocument"
    private let pathKey = "todoBar.lastWorkspacePath"
    private let legacyPathKey = "todoBar.lastPath"
    private let watcher = DirectoryWatcher()
    private var accessURL: URL?
    private var workspaceURL: URL?
    private var lastStamp: FileStamp?
    private var isPresentingFolderPanel = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.lastKnownPath = defaults.string(forKey: pathKey)
            ?? defaults.string(forKey: legacyPathKey)
            ?? ""
        restoreBookmark()
    }

    #if DEBUG
    /// Used by the `--snapshot` developer command to render the popover into
    /// a PNG for docs. It never persists the workspace.
    convenience init(snapshotWorkspace: URL) {
        self.init(defaults: UserDefaults(suiteName: "dev.erdemuslu.todobar.snapshot") ?? .standard)
        adoptWorkspace(snapshotWorkspace, persist: false)
    }
    #endif

    // MARK: - Public state

    var taskDocuments: [WorkspaceDocument] {
        workspace?.taskDocuments ?? []
    }

    var selectedDocumentID: String? {
        selectedDocument?.id
    }

    /// Folder label for the toolbar. The active list is shown by the list
    /// switcher instead of the title, so the toolbar keeps the hierarchy.
    var workspaceName: String {
        if let workspace {
            return workspace.rootURL.lastPathComponent
        }
        let name = (lastKnownPath as NSString).lastPathComponent
        return name.isEmpty ? "todo-bar" : name
    }

    // MARK: - Launch / selection

    private func restoreBookmark() {
        guard let data = defaults.data(forKey: bookmarkKey)
            ?? defaults.data(forKey: legacyBookmarkKey)
        else {
            state = .needsWorkspace
            return
        }

        do {
            var stale = false
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            if isDirectory(url) {
                adoptWorkspace(
                    url,
                    preferredFileID: defaults.string(forKey: selectionKey),
                    persist: stale
                )
            } else {
                // Migrate a bookmark saved by the single-file version.
                adoptWorkspace(
                    url.deletingLastPathComponent(),
                    preferredFileID: url.lastPathComponent,
                    persist: true
                )
            }
        } catch {
            state = .needsWorkspace
            stateDetail = L10n.string("The saved folder could not be opened. Reconnect.")
        }
    }

    func chooseWorkspace() {
        presentFolderPanel(
            title: L10n.string("Choose task folder"),
            message: L10n.string("Select the folder that contains your task files. An existing structure is used as-is; an empty folder can get a starter structure."),
            allowsFiles: true
        ) { [weak self] url in
            guard let self else { return }
            if self.isDirectory(url) {
                self.adoptWorkspace(url)
            } else {
                // Picking a single markdown file uses its folder as the
                // workspace and shows that file.
                self.adoptWorkspace(url.deletingLastPathComponent(), preferredFileID: url.lastPathComponent)
            }
        }
    }

    func createWorkspace() {
        presentFolderPanel(
            title: L10n.string("New task structure"),
            message: L10n.string("Choose the folder where task files should live. Existing files are kept; only missing files are created."),
            allowsFiles: false
        ) { [weak self] url in
            guard let self else { return }
            self.adoptWorkspace(url)
            if self.state == .needsScaffold {
                self.scaffoldWorkspace()
            }
        }
    }

    /// Presents the open panel on the next run loop. Menu actions can fire
    /// while the MenuBarExtra popover is dismissing; starting a modal panel in
    /// that window makes it fail to appear, so deferral is required.
    private func presentFolderPanel(
        title: String,
        message: String,
        allowsFiles: Bool,
        onSelect: @escaping (URL) -> Void
    ) {
        guard !isPresentingFolderPanel else { return }
        isPresentingFolderPanel = true

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            defer { self.isPresentingFolderPanel = false }
            NSApp.activate(ignoringOtherApps: true)

            let panel = NSOpenPanel()
            panel.title = title
            panel.message = message
            panel.prompt = L10n.string("Select")
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = true
            panel.canChooseFiles = allowsFiles
            panel.canCreateDirectories = true
            panel.allowedContentTypes = allowsFiles
                ? [.folder, self.markdownType, .plainText]
                : [.folder]
            guard panel.runModal() == .OK, let url = panel.url else { return }
            onSelect(url)
        }
    }

    /// Forgets the remembered folder and file selection. Markdown files on
    /// disk are never touched; only the app's own bookmarks and defaults.
    func resetWorkspaceSettings() {
        watcher.stop()
        accessURL?.stopAccessingSecurityScopedResource()
        accessURL = nil
        workspaceURL = nil
        lastStamp = nil
        document = nil
        selectedDocument = nil
        workspace = nil
        displayName = ""
        lastKnownPath = ""
        stateDetail = nil
        errorMessage = nil
        noticeMessage = nil

        defaults.removeObject(forKey: bookmarkKey)
        defaults.removeObject(forKey: legacyBookmarkKey)
        defaults.removeObject(forKey: selectionKey)
        defaults.removeObject(forKey: pathKey)
        defaults.removeObject(forKey: legacyPathKey)

        state = .needsWorkspace
    }

    /// Creates the missing starter files in the selected folder. Existing
    /// files are reported as skipped and left byte-identical.
    func scaffoldWorkspace() {
        guard let root = workspaceURL else { return }
        do {
            let result = try WorkspaceScaffolder.scaffold(
                in: root,
                today: TaskDate.todayString(),
                folderLabel: root.lastPathComponent
            )
            loadWorkspace(preferredFileID: result.created.first?.lastPathComponent)
            if result.created.isEmpty {
                noticeMessage = L10n.string("The structure already exists; no files were changed.")
            } else {
                noticeMessage = L10n.string("%ld files created.", result.created.count)
            }
        } catch let error as TodoBarError {
            errorMessage = error.localizedDescription
        } catch {
            errorMessage = L10n.string("The structure could not be created: %@", error.localizedDescription)
        }
    }

    func selectDocument(_ document: WorkspaceDocument) {
        guard document.role == .tasks else { return }
        select(document)
    }

    private var markdownType: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func adoptWorkspace(_ url: URL, preferredFileID: String? = nil, persist: Bool = true) {
        watcher.stop()
        accessURL?.stopAccessingSecurityScopedResource()
        accessURL = url.startAccessingSecurityScopedResource() ? url : nil

        workspaceURL = url
        lastKnownPath = url.path
        displayName = url.lastPathComponent
        lastStamp = nil
        document = nil
        selectedDocument = nil
        workspace = nil
        stateDetail = nil
        errorMessage = nil
        noticeMessage = nil

        if persist {
            persistBookmark(url)
        }
        startWatching(url)
        loadWorkspace(preferredFileID: preferredFileID)
    }

    private func persistBookmark(_ url: URL) {
        do {
            let data = try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            defaults.set(data, forKey: bookmarkKey)
            defaults.set(url.path, forKey: pathKey)
        } catch {
            // Non-sandboxed runs can still use the folder for this session.
            errorMessage = L10n.string("Could not save folder access: %@", error.localizedDescription)
        }
    }

    private func startWatching(_ url: URL) {
        watcher.start(directory: url) { [weak self] in
            self?.refresh()
        }
    }

    // MARK: - Loading

    func retry() {
        guard let root = workspaceURL else {
            chooseWorkspace()
            return
        }
        startWatching(root)
        loadWorkspace(preferredFileID: selectedDocument?.id)
    }

    /// Rescans the folder and reloads the visible document. Called on appear,
    /// after write failures, and (debounced) by the directory watcher, so a
    /// file added or edited in Obsidian shows up without a manual refresh.
    func refresh() {
        guard workspaceURL != nil else {
            state = .needsWorkspace
            return
        }
        loadWorkspace(preferredFileID: selectedDocument?.id)
    }

    private func loadWorkspace(preferredFileID: String?) {
        guard let root = workspaceURL else {
            state = .needsWorkspace
            return
        }
        guard FileManager.default.fileExists(atPath: root.path) else {
            workspace = nil
            selectedDocument = nil
            document = nil
            lastStamp = nil
            displayName = root.lastPathComponent
            state = .unavailable
            stateDetail = L10n.string("Folder not found. It may have been moved or deleted.")
            return
        }

        do {
            let scanned = try WorkspaceScanner.scan(root)
            workspace = scanned
            displayName = root.lastPathComponent

            let tasks = scanned.taskDocuments
            guard !tasks.isEmpty else {
                selectedDocument = nil
                document = nil
                lastStamp = nil
                state = .needsScaffold
                stateDetail = nil
                return
            }

            let remembered = preferredFileID.flatMap { scanned.document(withID: $0) }
            let visible: WorkspaceDocument
            if let remembered, remembered.role == .tasks {
                visible = remembered
            } else {
                visible = tasks[0]
            }
            select(visible)
        } catch let error as TodoBarError {
            workspace = nil
            selectedDocument = nil
            document = nil
            lastStamp = nil
            state = .unavailable
            stateDetail = error.localizedDescription
        } catch {
            workspace = nil
            selectedDocument = nil
            document = nil
            lastStamp = nil
            state = .unavailable
            stateDetail = error.localizedDescription
        }
    }

    private func select(_ document: WorkspaceDocument) {
        selectedDocument = document
        displayName = document.title
        defaults.set(document.id, forKey: selectionKey)
        loadDocument(document)
    }

    private func loadDocument(_ document: WorkspaceDocument) {
        let url = document.url
        guard FileManager.default.fileExists(atPath: url.path) else {
            self.document = nil
            lastStamp = nil
            state = .unavailable
            stateDetail = L10n.string("File not found. It may have been moved or deleted.")
            return
        }
        do {
            let text = try TaskFileStore.readText(at: url)
            self.document = MarkdownDocument(text: text)
            lastStamp = stamp(for: url)
            state = .ready
            stateDetail = nil
            errorMessage = nil
        } catch {
            self.document = nil
            lastStamp = nil
            state = .unavailable
            if !FileManager.default.isReadableFile(atPath: url.path) {
                stateDetail = L10n.string("No access to this file. Try selecting the folder again.")
            } else {
                stateDetail = error.localizedDescription
            }
        }
    }

    private func stamp(for url: URL) -> FileStamp? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }
        return FileStamp(
            modified: attributes[.modificationDate] as? Date,
            size: (attributes[.size] as? NSNumber)?.intValue,
            inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value
        )
    }

    // MARK: - Mutations

    func setCompleted(_ task: TaskItem, completed: Bool) {
        applyWrite { document in
            try document.textBySettingCompleted(
                originalLine: task.originalLine,
                completed: completed,
                today: TaskDate.todayString()
            )
        }
    }

    func setCancelled(_ task: TaskItem, cancelled: Bool) {
        applyWrite { document in
            try document.textBySettingStatus(
                cancelled ? .cancelled : .todo,
                originalLine: task.originalLine,
                today: TaskDate.todayString()
            )
        }
    }

    func delete(_ task: TaskItem) {
        applyWrite { document in
            try document.textByDeleting(originalLine: task.originalLine)
        }
    }

    @discardableResult
    func addTask(_ text: String, category: String?) -> Bool {
        applyWrite { document in
            try document.textByAddingTask(text, category: category)
        }
    }

    @discardableResult
    private func applyWrite(_ transform: (MarkdownDocument) throws -> String) -> Bool {
        guard let url = selectedDocument?.url, document != nil else { return false }

        // Obsidian Sync and other agents write to
        // the same files. Re-read immediately before writing so the surgical
        // change lands on the current file instead of a stale snapshot.
        guard FileManager.default.fileExists(atPath: url.path) else {
            refresh()
            errorMessage = L10n.string("File not found; the list was reloaded.")
            return false
        }

        do {
            let freshText = try TaskFileStore.readText(at: url)
            let freshDocument = MarkdownDocument(text: freshText)
            let newText = try transform(freshDocument)
            try TaskFileStore.write(newText, to: url)

            // Update the in-memory snapshot immediately so the directory
            // watcher does not treat our own write as an external change.
            self.document = MarkdownDocument(text: newText)
            self.lastStamp = stamp(for: url)
            self.state = .ready
            self.stateDetail = nil
            self.errorMessage = nil
            self.noticeMessage = nil
            return true
        } catch let error as TodoBarError {
            switch error {
            case .duplicateTaskLines:
                if let document = selectedDocument ?? workspaceDocument(for: url) {
                    loadDocument(document)
                }
                noticeMessage = L10n.string("Multiple tasks share the same text.")
            case .taskNotFound, .readOnlyTask:
                if let document = selectedDocument ?? workspaceDocument(for: url) {
                    loadDocument(document)
                }
                errorMessage = error.localizedDescription
            default:
                errorMessage = error.localizedDescription
            }
            return false
        } catch {
            errorMessage = L10n.string("Could not write to the file: %@", error.localizedDescription)
            return false
        }
    }

    private func workspaceDocument(for url: URL) -> WorkspaceDocument? {
        workspace?.documents.first { $0.url == url }
    }

    // MARK: - Presentation helpers

    var categoryFingerprint: String {
        document?.categoryTitles.joined(separator: "|") ?? ""
    }

    func revealInFinder() {
        NSApp.activate(ignoringOtherApps: true)
        if let url = selectedDocument?.url, FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else if let url = workspaceURL {
            NSWorkspace.shared.open(url)
        }
    }
}
