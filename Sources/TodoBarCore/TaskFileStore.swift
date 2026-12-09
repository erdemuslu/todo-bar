import Darwin
import Foundation

/// Reads and atomically writes the markdown file. Writes go to a temporary
/// file in the same directory (so `rename(2)` is atomic), preserving the
/// original POSIX permissions.
public enum TaskFileStore: Sendable {
    public static func readText(at url: URL) throws -> String {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw TodoBarError.readFailed(error.localizedDescription)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw TodoBarError.notUTF8
        }
        return text
    }

    public static func write(_ text: String, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let temporaryURL = directory.appendingPathComponent(
            ".\(url.lastPathComponent).\(UUID().uuidString).tmp"
        )
        let permissions = originalPermissions(at: url)

        do {
            try Data(text.utf8).write(to: temporaryURL)
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: permissions)],
                ofItemAtPath: temporaryURL.path
            )
            guard rename(temporaryURL.path, url.path) == 0 else {
                let code = errno
                try? FileManager.default.removeItem(at: temporaryURL)
                throw TodoBarError.writeFailed(String(cString: strerror(code)))
            }
        } catch let error as TodoBarError {
            throw error
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw TodoBarError.writeFailed(error.localizedDescription)
        }
    }

    /// Defaults to 0644 when the original file cannot be stat'ed.
    private static func originalPermissions(at url: URL) -> Int {
        guard
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
            let permissions = attributes[.posixPermissions] as? NSNumber
        else {
            return 0o644
        }
        return permissions.intValue & 0o7777
    }
}
