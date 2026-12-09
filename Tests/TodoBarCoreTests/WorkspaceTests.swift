import XCTest

@testable import TodoBarCore

final class WorkspaceTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TodoBarWorkspaceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ text: String, as name: String) throws {
        try Data(text.utf8).write(to: root.appendingPathComponent(name))
    }

    private func item(_ name: String) -> String {
        let text = """
        ---
        title: "\(name)"
        type: todo-list
        domain: personal
        created: 2026-12-08
        ---

        ## Başlık
        - [ ] görev
        """
        return text
    }

    // MARK: - Discovery

    func testTodoListFolderIsAdoptedAsIs() throws {
        try write(
            """
            ---
            title: "Personal Tasks"
            type: todo-list
            category: personal
            domain: work
            ---

            ## ⚡ Günlük
            - [x] eski görev ✅ 2026-08-25
            """,
            as: "🏠 Personal Tasks.md"
        )
        try write(item("Work Tasks"), as: "🏢 Work Tasks.md")
        try write(
            """
            ---
            title: "Task Dashboard"
            type: tasks-dashboard
            ---

            ```tasks
            not done
            ```
            """,
            as: "📋 Task Dashboard.md"
        )

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertFalse(workspace.isEmpty)
        XCTAssertEqual(workspace.taskDocuments.map(\.title), ["Personal Tasks", "Work Tasks"])
        XCTAssertEqual(workspace.dashboardDocuments.map(\.title), ["Task Dashboard"])
        XCTAssertEqual(workspace.taskDocuments.first?.category, "personal")
        XCTAssertEqual(workspace.taskDocuments.first?.domain, "work")
        XCTAssertEqual(workspace.taskDocuments.first?.openTaskCount, 0)
        XCTAssertEqual(workspace.taskDocuments.last?.openTaskCount, 1)
        XCTAssertEqual(workspace.documents.first?.role, .tasks)
    }

    func testUntypedFileIsIgnoredEvenWhenItContainsTasks() throws {
        try write("# Notlar\n\nsadece metin\n", as: "notlar.md")
        try write("# Görevler\n\n- [ ] gerçek görev\n", as: "gorevler.md")

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertTrue(workspace.taskDocuments.isEmpty)
    }

    func testOnlyTodoListTypeIsAdopted() throws {
        try write(item("Liste"), as: "liste.md")
        try write(
            """
            ---
            type: task-list
            ---

            ## A
            - [ ] proje checklist'i
            """,
            as: "checklist.md"
        )
        try write(
            """
            ---
            type: tasks
            ---

            ## A
            - [ ] eski tip
            """,
            as: "eski.md"
        )

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertEqual(workspace.taskDocuments.map(\.title), ["Liste"])
    }

    func testNestedListsAreFoundButArchiveIsExcluded() throws {
        let nested = root.appendingPathComponent("Projects", isDirectory: true)
        let archive = root.appendingPathComponent("Archive", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)

        try write(item("Ana Liste"), as: "ana.md")
        try Data(item("Alt Liste").utf8).write(to: nested.appendingPathComponent("alt.md"))
        try Data(
            """
            ---
            title: "Archive 2026"
            type: todo-archive
            ---

            ## Liste — Kategori
            - [x] archived ✅ 2026-12-01
            """.utf8
        ).write(to: archive.appendingPathComponent("Archive 2026.md"))

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertEqual(workspace.taskDocuments.map(\.title), ["Alt Liste", "Ana Liste"])
        XCTAssertEqual(workspace.taskDocuments.map(\.id), ["Projects/alt.md", "ana.md"])
    }

    func testTypedNoteIsIgnoredEvenWhenItHasCheckboxes() throws {
        try write(
            """
            ---
            type: note
            ---

            - [ ] toplantı aksiyonu
            """,
            as: "toplanti.md"
        )

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertTrue(workspace.isEmpty)
        XCTAssertTrue(workspace.documents.isEmpty)
    }

    func testBlankPlaceholdersAreFlaggedAndNotCounted() throws {
        try write(
            """
            ---
            title: "Personal Tasks"
            type: todo-list
            ---

            ## ⚡ Günlük
            - [ ] 
            - [ ] gerçek
            - [x] bitmiş ✅ 2026-08-25
            """,
            as: "🏠 Personal Tasks.md"
        )

        let workspace = try WorkspaceScanner.scan(root)
        let document = try XCTUnwrap(workspace.taskDocuments.first)

        XCTAssertEqual(document.openTaskCount, 1)

        let text = try TaskFileStore.readText(at: document.url)
        let parsed = MarkdownDocument(text: text)
        XCTAssertEqual(parsed.tasks.filter(\.isBlank).count, 1)
        XCTAssertEqual(parsed.tasks.filter { !$0.isBlank }.count, 2)

        let blankLine = try XCTUnwrap(parsed.tasks.first { $0.isBlank })
        XCTAssertTrue(blankLine.originalLine.hasPrefix("- [ ]"))
        XCTAssertEqual(blankLine.body, "")
    }

    func testOrderFrontmatterWinsOverFileNames() throws {
        try write(
            """
            ---
            title: "İkinci"
            type: todo-list
            order: 2
            ---
            """,
            as: "a.md"
        )
        try write(
            """
            ---
            title: "Birinci"
            type: todo-list
            order: 1
            ---
            """,
            as: "z.md"
        )

        let workspace = try WorkspaceScanner.scan(root)

        XCTAssertEqual(workspace.taskDocuments.map(\.title), ["Birinci", "İkinci"])
    }

    func testScanDoesNotModifyAnyFile() throws {
        let name = "🏠 Personal Tasks.md"
        let text = """
        ---
        title: "Personal Tasks"
        type: todo-list
        ---

        ## A
        - [ ]   çok    boşluklu satır
        """
        try write(text, as: name)

        _ = try WorkspaceScanner.scan(root)

        let after = try String(
            contentsOf: root.appendingPathComponent(name),
            encoding: .utf8
        )
        XCTAssertEqual(after, text)
    }

    func testMissingFolderThrows() {
        let missing = root.appendingPathComponent("yok", isDirectory: true)

        XCTAssertThrowsError(try WorkspaceScanner.scan(missing)) { error in
            guard case TodoBarError.workspaceUnreadable = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    // MARK: - Scaffolding

    func testScaffoldCreatesStarterStructure() throws {
        let result = try WorkspaceScaffolder.scaffold(
            in: root,
            today: "2026-12-08",
            folderLabel: "Tasks"
        )

        XCTAssertEqual(result.created.count, 3)
        XCTAssertTrue(result.skipped.isEmpty)
        XCTAssertEqual(
            Set(result.created.map(\.lastPathComponent)),
            Set(WorkspaceScaffolder.fileNames)
        )

        let workspace = try WorkspaceScanner.scan(root)
        XCTAssertEqual(workspace.taskDocuments.count, 2)
        XCTAssertEqual(workspace.dashboardDocuments.count, 1)

        let dashboard = try String(
            contentsOf: workspace.dashboardDocuments[0].url,
            encoding: .utf8
        )
        XCTAssertTrue(dashboard.contains("type: tasks-dashboard"))
        XCTAssertTrue(dashboard.contains("path includes Tasks"))
        XCTAssertTrue(dashboard.contains("path includes Tasks/🏢 Work Tasks.md"))
        XCTAssertTrue(dashboard.contains("path includes Tasks/🏠 Personal Tasks.md"))

        let personal = try XCTUnwrap(
            workspace.taskDocuments.first { $0.title == "Personal Tasks" }
        )
        let personalText = try TaskFileStore.readText(at: personal.url)
        XCTAssertTrue(personalText.contains("type: todo-list"))
        XCTAssertTrue(personalText.contains("domain: personal"))
        XCTAssertTrue(personalText.contains("## ⚡ Focus"))
        XCTAssertTrue(personalText.contains("## 🫀 Health"))
    }

    func testScaffoldIsIdempotentAndNeverOverwrites() throws {
        let personalURL = root.appendingPathComponent(WorkspaceScaffolder.fileNames[0])
        let custom = "elle yazılmış içerik\n"
        try Data(custom.utf8).write(to: personalURL)

        let result = try WorkspaceScaffolder.scaffold(
            in: root,
            today: "2026-12-08",
            folderLabel: "Tasks"
        )

        XCTAssertEqual(result.created.count, 2)
        XCTAssertEqual(result.skipped.map(\.lastPathComponent), [WorkspaceScaffolder.fileNames[0]])
        XCTAssertEqual(try String(contentsOf: personalURL, encoding: .utf8), custom)

        let again = try WorkspaceScaffolder.scaffold(
            in: root,
            today: "2026-12-08",
            folderLabel: "Tasks"
        )
        XCTAssertTrue(again.created.isEmpty)
        XCTAssertEqual(again.skipped.count, 3)
    }

    func testScaffoldedDocumentsAreEditable() throws {
        try WorkspaceScaffolder.scaffold(in: root, today: "2026-12-08", folderLabel: "Tasks")
        let workspace = try WorkspaceScanner.scan(root)
        let personal = try XCTUnwrap(workspace.taskDocuments.first)
        let url = personal.url

        let source = try TaskFileStore.readText(at: url)
        let document = MarkdownDocument(text: source)
        let category = try XCTUnwrap(document.categoryTitles.first)
        let updated = try document.textByAddingTask("Yeni görev", category: category)
        try TaskFileStore.write(updated, to: url)

        let reloaded = MarkdownDocument(text: try TaskFileStore.readText(at: url))
        XCTAssertEqual(reloaded.tasks.map(\.title), ["Yeni görev"])

        let readded = try reloaded.textBySettingCompleted(
            originalLine: "- [ ] Yeni görev",
            completed: true,
            today: "2026-12-08"
        )
        XCTAssertTrue(readded.contains("- [x] Yeni görev ✅ 2026-12-08"))
        XCTAssertTrue(readded.contains("type: todo-list"))
    }

    func testScaffoldCreatesMissingFolder() throws {
        let nested = root.appendingPathComponent("new/Tasks", isDirectory: true)

        let result = try WorkspaceScaffolder.scaffold(in: nested, today: "2026-12-08")

        XCTAssertEqual(result.created.count, 3)
        XCTAssertTrue(FileManager.default.fileExists(atPath: nested.path))
    }
}

final class FrontmatterTests: XCTestCase {
    func testParsesKeysCaseInsensitivelyAndUnquotesValues() {
        let frontmatter = Frontmatter(
            text: """
            ---
            Title: "Personal Tasks"
            TYPE: 'todo-list'
            category: personal
            ---

            gövde
            """
        )

        XCTAssertEqual(frontmatter?["title"], "Personal Tasks")
        XCTAssertEqual(frontmatter?["type"], "todo-list")
        XCTAssertEqual(frontmatter?["category"], "personal")
        XCTAssertNil(frontmatter?["missing"])
    }

    func testUnclosedOrAbsentBlockIsNotFrontmatter() {
        XCTAssertNil(Frontmatter(text: "---\ntitle: A\n"))
        XCTAssertNil(Frontmatter(text: "# Başlık\n\ntype: task-list\n"))
    }

    func testNestedOrCommentedLinesAreSkipped() {
        let frontmatter = Frontmatter(
            text: """
            ---
            title: A
            tags:
              - bir
              - iki
            nested:
              key: value
            ---
            """
        )

        XCTAssertEqual(frontmatter?["title"], "A")
        XCTAssertNil(frontmatter?["tags"])
        XCTAssertNil(frontmatter?["key"])
    }
}
