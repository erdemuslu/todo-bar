import Foundation

/// One parsed task line, keeping every piece of the original line so a write
/// can rebuild it byte-for-byte apart from the two characters the contract
/// allows us to change.
struct ParsedTaskLine: Sendable, Equatable {
    let indent: String
    let bullet: Character
    let gapAfterBullet: String
    let statusCharacter: Character
    let gapAfterCheckbox: String
    let body: String

    /// Rebuilds the line with a new status character and body.
    func line(statusCharacter: Character, body: String) -> String {
        indent
            + String(bullet)
            + gapAfterBullet
            + "["
            + String(statusCharacter)
            + "]"
            + gapAfterCheckbox
            + body
    }

    /// Parses `^(\s*)([-*+])\s+\[(.)\]\s+(.*)$` manually. Manual parsing keeps
    /// exact source ranges, which is what makes surgical writes possible.
    static func parse(_ line: String) -> ParsedTaskLine? {
        var index = line.startIndex

        let indentStart = index
        while index < line.endIndex, isHorizontalWhitespace(line[index]) {
            index = line.index(after: index)
        }
        let indent = String(line[indentStart..<index])

        guard index < line.endIndex, isBullet(line[index]) else { return nil }
        let bullet = line[index]
        index = line.index(after: index)

        let gapStart = index
        while index < line.endIndex, isWhitespace(line[index]) {
            index = line.index(after: index)
        }
        guard index > gapStart else { return nil }
        let gapAfterBullet = String(line[gapStart..<index])

        guard index < line.endIndex, line[index] == "[" else { return nil }
        index = line.index(after: index)

        guard index < line.endIndex else { return nil }
        let statusCharacter = line[index]
        index = line.index(after: index)

        guard index < line.endIndex, line[index] == "]" else { return nil }
        index = line.index(after: index)

        let gapStart2 = index
        while index < line.endIndex, isWhitespace(line[index]) {
            index = line.index(after: index)
        }
        guard index > gapStart2 else { return nil }
        let gapAfterCheckbox = String(line[gapStart2..<index])

        return ParsedTaskLine(
            indent: indent,
            bullet: bullet,
            gapAfterBullet: gapAfterBullet,
            statusCharacter: statusCharacter,
            gapAfterCheckbox: gapAfterCheckbox,
            body: String(line[index...])
        )
    }

    private static func isBullet(_ character: Character) -> Bool {
        character == "-" || character == "*" || character == "+"
    }

    private static func isHorizontalWhitespace(_ character: Character) -> Bool {
        character == " " || character == "\t"
    }

    private static func isWhitespace(_ character: Character) -> Bool {
        character.isWhitespace
    }
}
