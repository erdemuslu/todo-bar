import XCTest

@testable import TodoBarCore

final class MarkdownDocumentTests: XCTestCase {
    private let today = "2026-12-08"

    // MARK: - Parsing

    func testGroupsTasksByLevelTwoHeadings() {
        let text = """
        - [ ] Önce

        # Başlık

        ## İş
        - [ ] A
        ### Alt başlık
        - [ ] B
        ## Ev
        - [ ] C
        """
        let document = MarkdownDocument(text: text)

        XCTAssertEqual(document.categories.map(\.title), ["İş", "Ev"])
        XCTAssertEqual(document.sections.count, 3)
        XCTAssertEqual(document.sections[0].title, "Kategorisiz")
        XCTAssertEqual(document.sections[0].tasks.map(\.title), ["Önce"])
        XCTAssertEqual(document.sections[1].title, "İş")
        XCTAssertEqual(document.sections[1].tasks.map(\.title), ["A", "B"])
        XCTAssertEqual(document.sections[2].title, "Ev")
        XCTAssertEqual(document.sections[2].tasks.map(\.title), ["C"])
    }

    func testAllStatusCharacters() {
        let text = """
        ## Durumlar
        - [ ] todo
        - [x] done
        - [X] done büyük
        - [/] devam
        - [-] iptal
        - [?] bilinmeyen
        """
        let document = MarkdownDocument(text: text)
        XCTAssertEqual(document.tasks.count, 6)
        XCTAssertEqual(document.tasks[0].status, .todo)
        XCTAssertEqual(document.tasks[1].status, .done)
        XCTAssertEqual(document.tasks[2].status, .done)
        XCTAssertEqual(document.tasks[3].status, .inProgress)
        XCTAssertEqual(document.tasks[4].status, .cancelled)
        XCTAssertEqual(document.tasks[5].status, .unknown("?"))

        XCTAssertEqual(document.tasks.filter(\.isWritable).count, 4)
        XCTAssertEqual(document.completedTasks.count, 3)
        XCTAssertEqual(document.openTasks.count, 3)
    }

    func testFencedCodeBlocksAreSkipped() {
        let text = """
        ## Tasks
        - [ ] gerçek
        ```tasks
        not done
        - [ ] sahte
        ```
        ~~~
        - [ ] tilde sahte
        ~~~
        - [ ] sonra
        """
        let document = MarkdownDocument(text: text)
        XCTAssertEqual(document.tasks.map(\.title), ["gerçek", "sonra"])
        XCTAssertEqual(document.fencedCodeLineRanges.count, 2)
    }

    func testUnclosedFenceSkipsToEndOfFile() {
        let text = """
        ## Tasks
        - [ ] gerçek
        ```
        - [ ] sahte
        """
        let document = MarkdownDocument(text: text)
        XCTAssertEqual(document.tasks.map(\.title), ["gerçek"])
    }

    func testFrontmatterIsSkippedEntirely() {
        let text = """
        ---
        app: todo-bar
        ## kategorisiz olmalı
        - [ ] sahte
        ---
        ## Gerçek
        - [ ] görev
        """
        let document = MarkdownDocument(text: text)
        XCTAssertEqual(document.categories.map(\.title), ["Gerçek"])
        XCTAssertEqual(document.tasks.map(\.title), ["görev"])
        XCTAssertEqual(document.frontmatterLineRange, 0..<5)
    }

    func testMetadataIsParsedForDisplayAndStrippedFromTitle() {
        let text = """
        ## Meta
        - [ ] Rapor yaz 📅 2026-12-09 ⏫ #iş [[Proje]]
        """
        let document = MarkdownDocument(text: text)
        let task = try! XCTUnwrap(document.tasks.first)
        XCTAssertEqual(task.title, "Rapor yaz [[Proje]]")
        XCTAssertEqual(task.metadata.due, "2026-12-09")
        XCTAssertEqual(task.metadata.priority, .high)
        XCTAssertEqual(task.metadata.tags, ["iş"])
        XCTAssertEqual(task.metadata.wikilinks, ["Proje"])
        XCTAssertEqual(task.body, "Rapor yaz 📅 2026-12-09 ⏫ #iş [[Proje]]")
    }

    func testBodyAndBulletVariantsArePreserved() {
        let text = """
        ## Biçim
          * [x] Yıldız   iki boşluk ✅ 2026-12-01
        \t+ [/] Artı
        """
        let document = MarkdownDocument(text: text)
        XCTAssertEqual(document.tasks.count, 2)
        XCTAssertEqual(document.tasks[0].indent, "  ")
        XCTAssertEqual(document.tasks[0].bullet, "*")
        XCTAssertEqual(document.tasks[0].body, "Yıldız   iki boşluk ✅ 2026-12-01")
        XCTAssertEqual(document.tasks[0].metadata.doneDate, "2026-12-01")
        XCTAssertEqual(document.tasks[1].indent, "\t")
        XCTAssertEqual(document.tasks[1].bullet, "+")
        XCTAssertEqual(document.tasks[1].status, .inProgress)
    }

    // MARK: - Completion writes

    func testCompletingTaskAppendsTodayOnceAndIsIdempotent() throws {
        let source = "## A\n- [ ] Task"
        let document = MarkdownDocument(text: source)

        let done = try document.textBySettingCompleted(
            originalLine: "- [ ] Task",
            completed: true,
            today: today
        )
        XCTAssertEqual(done, "## A\n- [x] Task ✅ 2026-12-08")

        let doneDocument = MarkdownDocument(text: done)
        let doneAgain = try doneDocument.textBySettingCompleted(
            originalLine: "- [x] Task ✅ 2026-12-08",
            completed: true,
            today: today
        )
        XCTAssertEqual(doneAgain, done)
        XCTAssertEqual(doneAgain.components(separatedBy: "✅").count - 1, 1)
    }

    func testReopeningTaskRemovesDoneDate() throws {
        let source = "## A\n- [x] Task ✅ 2026-12-08"
        let document = MarkdownDocument(text: source)
        let reopened = try document.textBySettingCompleted(
            originalLine: "- [x] Task ✅ 2026-12-08",
            completed: false,
            today: today
        )
        XCTAssertEqual(reopened, "## A\n- [ ] Task")
    }

    func testCancellingTaskWritesStatusAndCancelDate() throws {
        let line = "- [ ] Task 📅 2026-12-10"
        let document = MarkdownDocument(text: "## A\n\(line)")
        let cancelled = try document.textBySettingStatus(
            .cancelled,
            originalLine: line,
            today: today
        )
        XCTAssertEqual(cancelled, "## A\n- [-] Task 📅 2026-12-10 ❌ 2026-12-08")
    }

    func testCancellingRemovesDoneDateAndCompletingRemovesCancelDate() throws {
        let cancelledLine = "- [-] Task ❌ 2025-01-01"
        let cancelledDocument = MarkdownDocument(text: "## A\n\(cancelledLine)")
        let completed = try cancelledDocument.textBySettingStatus(
            .done,
            originalLine: cancelledLine,
            today: today
        )
        XCTAssertEqual(completed, "## A\n- [x] Task ✅ 2026-12-08")

        let doneLine = "- [x] Task ✅ 2025-01-01"
        let doneDocument = MarkdownDocument(text: "## A\n\(doneLine)")
        let cancelled = try doneDocument.textBySettingStatus(
            .cancelled,
            originalLine: doneLine,
            today: today
        )
        XCTAssertEqual(cancelled, "## A\n- [-] Task ❌ 2026-12-08")
    }

    func testReopeningCancelledTaskClearsCancelDate() throws {
        let line = "- [-] Task ❌ 2025-01-01"
        let document = MarkdownDocument(text: "## A\n\(line)")
        let reopened = try document.textBySettingStatus(.todo, originalLine: line, today: today)
        XCTAssertEqual(reopened, "## A\n- [ ] Task")
    }

    func testCompletingReplacesAnOldDoneDate() throws {
        let source = "## A\n- [x] Task ✅ 2025-01-01 ek bilgi"
        let document = MarkdownDocument(text: source)
        let done = try document.textBySettingCompleted(
            originalLine: "- [x] Task ✅ 2025-01-01 ek bilgi",
            completed: true,
            today: today
        )
        XCTAssertEqual(done, "## A\n- [x] Task ek bilgi ✅ 2026-12-08")
    }

    func testToggleOnlyChangesTheAffectedLine() throws {
        let source = """
        ---
        app: todo-bar
        schema: 1
        ---
        # Görevler

        ## İş
        - [ ] Birinci
        - [x] İkinci ✅ 2026-12-01
        Düz metin.
        - [ ] Üçüncü

        ## Ev
        - [ ] Alışveriş
        """
        let document = MarkdownDocument(text: source)
        let result = try document.textBySettingCompleted(
            originalLine: "- [ ] Birinci",
            completed: true,
            today: today
        )
        let expected = source.replacingOccurrences(
            of: "- [ ] Birinci",
            with: "- [x] Birinci ✅ 2026-12-08"
        )
        XCTAssertEqual(result, expected)
    }

    func testTogglePreservesTrailingNewlineState() throws {
        let withNewline = "## A\n- [ ] Task\n"
        let withoutNewline = "## A\n- [ ] Task"

        let doc1 = MarkdownDocument(text: withNewline)
        let result1 = try doc1.textBySettingCompleted(
            originalLine: "- [ ] Task",
            completed: true,
            today: today
        )
        XCTAssertTrue(result1.hasSuffix("\n"))
        XCTAssertEqual(result1, "## A\n- [x] Task ✅ 2026-12-08\n")

        let doc2 = MarkdownDocument(text: withoutNewline)
        let result2 = try doc2.textBySettingCompleted(
            originalLine: "- [ ] Task",
            completed: true,
            today: today
        )
        XCTAssertFalse(result2.hasSuffix("\n"))
        XCTAssertEqual(result2, "## A\n- [x] Task ✅ 2026-12-08")
    }

    func testCRLFFileStaysCRLF() throws {
        let source = "## A\r\n- [ ] Task\r\n- [ ] Other\r\n"
        let document = MarkdownDocument(text: source)
        XCTAssertEqual(document.lineEnding, "\r\n")

        let result = try document.textBySettingCompleted(
            originalLine: "- [ ] Task",
            completed: true,
            today: today
        )
        XCTAssertEqual(result, "## A\r\n- [x] Task ✅ 2026-12-08\r\n- [ ] Other\r\n")
        XCTAssertFalse(
            result.replacingOccurrences(of: "\r\n", with: "").contains("\n"),
            "Result must not contain bare LF line endings"
        )
    }

    func testDuplicateTaskLinesAbortTheWrite() {
        let source = "## A\n- [ ] Aynı\n## B\n- [ ] Aynı"
        let document = MarkdownDocument(text: source)

        XCTAssertThrowsError(
            try document.textBySettingCompleted(
                originalLine: "- [ ] Aynı",
                completed: true,
                today: today
            )
        ) { error in
            guard case TodoBarError.duplicateTaskLines(let count) = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
            XCTAssertEqual(count, 2)
        }

        XCTAssertThrowsError(try document.textByDeleting(originalLine: "- [ ] Aynı")) { error in
            guard case TodoBarError.duplicateTaskLines = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    func testInProgressAndUnknownTasksCannotBeToggled() {
        let source = "## A\n- [/] Devam eden\n- [?] Bilinmeyen"
        let document = MarkdownDocument(text: source)
        for line in ["- [/] Devam eden", "- [?] Bilinmeyen"] {
            XCTAssertThrowsError(
                try document.textBySettingCompleted(originalLine: line, completed: true, today: today)
            ) { error in
                guard case TodoBarError.readOnlyTask = error else {
                    return XCTFail("Beklenmeyen hata: \(error)")
                }
            }
        }
    }

    func testMissingTaskAbortsTheWrite() {
        let document = MarkdownDocument(text: "## A\n- [ ] Task")
        XCTAssertThrowsError(
            try document.textBySettingCompleted(originalLine: "- [ ] Yok", completed: true, today: today)
        ) { error in
            guard case TodoBarError.taskNotFound = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    // MARK: - Add / delete

    func testAddingTaskInsertsAfterLastTaskOfCategory() throws {
        let source = "## A\n- [ ] bir\n- [ ] iki\n## B\n"
        let document = MarkdownDocument(text: source)
        let result = try document.textByAddingTask("üç", category: "A")
        XCTAssertEqual(result, "## A\n- [ ] bir\n- [ ] iki\n- [ ] üç\n## B\n")
    }

    func testAddingTaskToEmptyCategoryInsertsRightAfterHeading() throws {
        let source = "## A\n- [ ] bir\n## B\n\nMetin\n"
        let document = MarkdownDocument(text: source)
        let result = try document.textByAddingTask("yeni", category: "B")
        XCTAssertEqual(result, "## A\n- [ ] bir\n## B\n- [ ] yeni\n\nMetin\n")
    }

    func testAddingTaskWithNewCategoryAppendsBlankLineHeadingAndTask() throws {
        let source = "## A\n- [ ] bir\n"
        let document = MarkdownDocument(text: source)
        let result = try document.textByAddingTask("yeni", category: "## Yeni Kategori")
        XCTAssertEqual(result, "## A\n- [ ] bir\n\n## Yeni Kategori\n- [ ] yeni\n")
    }

    func testAddingTaskRequiresACategory() {
        let document = MarkdownDocument(text: "- [ ] bir\n## A\n- [ ] iki\n")
        XCTAssertThrowsError(try document.textByAddingTask("sıfır", category: nil)) { error in
            guard case TodoBarError.categoryRequired = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    func testAddingToCategoryWithSubtasksInsertsAfterLastSubtask() throws {
        let source = """
        ## A
        - [ ] üst
            - [ ] alt bir
            - [ ] alt iki
        ## B
        """
        let document = MarkdownDocument(text: source)
        let result = try document.textByAddingTask("yeni", category: "A")
        XCTAssertEqual(
            result,
            """
            ## A
            - [ ] üst
                - [ ] alt bir
                - [ ] alt iki
            - [ ] yeni
            ## B
            """
        )
    }

    func testAddingRejectsEmptyText() {
        let document = MarkdownDocument(text: "## A\n")
        XCTAssertThrowsError(try document.textByAddingTask("   \n", category: "A")) { error in
            guard case TodoBarError.emptyTaskText = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    func testDeletingTaskRemovesOnlyThatLine() throws {
        let source = "## A\n- [ ] bir\n- [ ] iki\n- [ ] üç\n## B\n"
        let document = MarkdownDocument(text: source)
        let result = try document.textByDeleting(originalLine: "- [ ] iki")
        XCTAssertEqual(result, "## A\n- [ ] bir\n- [ ] üç\n## B\n")
    }

    func testCRLFAddAndDeleteKeepCRLF() throws {
        let source = "## A\r\n- [ ] bir\r\n"
        let document = MarkdownDocument(text: source)
        let added = try document.textByAddingTask("iki", category: "A")
        XCTAssertEqual(added, "## A\r\n- [ ] bir\r\n- [ ] iki\r\n")

        let addedDocument = MarkdownDocument(text: added)
        let deleted = try addedDocument.textByDeleting(originalLine: "- [ ] bir")
        XCTAssertEqual(deleted, "## A\r\n- [ ] iki\r\n")
    }

    func testAddPreservesMissingTrailingNewline() throws {
        let source = "## A\n- [ ] bir"
        let document = MarkdownDocument(text: source)
        let result = try document.textByAddingTask("iki", category: "A")
        XCTAssertEqual(result, "## A\n- [ ] bir\n- [ ] iki")
    }
}
