import XCTest

@testable import TodoBarCore

final class TaskFileStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("TodoBarTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testWriteReplacesContentAtomicallyAndPreservesPermissions() throws {
        let file = directory.appendingPathComponent("görevler.md")
        try "- [ ] eski\n".write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: 0o640)],
            ofItemAtPath: file.path
        )

        try TaskFileStore.write("## A\n- [ ] yeni\n", to: file)

        XCTAssertEqual(try TaskFileStore.readText(at: file), "## A\n- [ ] yeni\n")
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        let permissions = try XCTUnwrap(attributes[.posixPermissions] as? NSNumber)
        XCTAssertEqual(permissions.intValue & 0o777, 0o640)

        let leftovers = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".tmp") }
        XCTAssertTrue(leftovers.isEmpty, "Temp files must not be left behind: \(leftovers)")
    }

    func testReadRejectsInvalidUTF8() throws {
        let file = directory.appendingPathComponent("bozuk.md")
        try Data([0xFF, 0xFE, 0x00]).write(to: file)

        XCTAssertThrowsError(try TaskFileStore.readText(at: file)) { error in
            guard case TodoBarError.notUTF8 = error else {
                return XCTFail("Beklenmeyen hata: \(error)")
            }
        }
    }

    func testWriteAfterExternalEditPreservesTheOtherChange() throws {
        let file = directory.appendingPathComponent("liste.md")
        let original = "## A\n- [ ] bir\n- [ ] iki\n"
        try original.write(to: file, atomically: true, encoding: .utf8)

        let stale = MarkdownDocument(text: original)
        let target = try XCTUnwrap(stale.tasks.first)

        // Another writer (Obsidian Sync, an agent) appends a task after the
        // app took its snapshot.
        let external = original.replacingOccurrences(
            of: "- [ ] iki\n",
            with: "- [ ] iki\n- [ ] dışarıdan\n"
        )
        try external.write(to: file, atomically: true, encoding: .utf8)

        // The app re-reads immediately before writing and applies the change
        // to the current file, not to the stale snapshot.
        let fresh = MarkdownDocument(text: try TaskFileStore.readText(at: file))
        let updated = try fresh.textBySettingCompleted(
            originalLine: target.originalLine,
            completed: true,
            today: "2026-12-08"
        )
        try TaskFileStore.write(updated, to: file)

        XCTAssertEqual(
            try TaskFileStore.readText(at: file),
            "## A\n- [x] bir ✅ 2026-12-08\n- [ ] iki\n- [ ] dışarıdan\n"
        )
    }

    func testWriteMatchesDocumentOutputForCRLFAndHeading() throws {
        let file = directory.appendingPathComponent("crlf.md")
        let source = "## A\r\n- [ ] Task\r\n"
        try source.write(to: file, atomically: true, encoding: .utf8)

        let document = MarkdownDocument(text: try TaskFileStore.readText(at: file))
        let updated = try document.textBySettingCompleted(
            originalLine: "- [ ] Task",
            completed: true,
            today: "2026-12-08"
        )
        try TaskFileStore.write(updated, to: file)

        let data = try Data(contentsOf: file)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertEqual(text, "## A\r\n- [x] Task ✅ 2026-12-08\r\n")
    }
}
