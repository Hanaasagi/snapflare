import CoreGraphics
import Foundation

/// Where the values of a page are, from where its lines are and from nothing else (F-103,
/// ADR-029): which line is the key of which value.
///
/// A page that is laid out as a card, a form or a table has its keys in one place and its values in
/// another, and the recognizer reads each as a line of its own. Four arrangements are told apart:
///
/// - *beside*: the value is the nearest line to the right of its key, on the same row;
/// - *inline*: the key and the value are one line, with a colon between them;
/// - *below*: the value is the line under the key, begins where the key begins, and is nearer to
///   the key than to whatever comes after it;
/// - *column*: the key is a heading of a table, and the values are the cells under it.
///
/// A slot says which line is the key of which value, and nothing of what the value is: that is for
/// the evidence of the key, of the value and of its characters (`Evidence`).
enum KeyValueLayout {
    /// A value, and the line that says what it is.
    struct Slot: Equatable, Sendable {
        enum Arrangement: Sendable { case beside, inline, below, column }

        /// Where the value is.
        enum Value: Equatable, Sendable {
            /// A line of its own.
            case line(Int)
            /// Some characters of a line, which is also the key.
            case characters(line: Int, range: Range<String.Index>)
        }

        let key: Int
        let value: Value
        let arrangement: Arrangement
    }

    /// The most characters that a key has.
    static let longestKey = 32

    /// The fewest lines in a row that make it the heading of a table.
    static let fewestHeadings = 3

    /// How far a line may overlap the end of another and still be to the right of it, or the
    /// bottom of another and still be under it, in points: the places of two lines that touch are
    /// not exact.
    private static let overlap: CGFloat = 2

    /// The slots of the lines of a page: for each line that may be a key, where its value is.
    ///
    /// - Parameter isLabel: Whether a text is a label that is known to say what a value is
    ///   ("手机号码"). Such a line is a key even where nothing else would make it one, and keeps
    ///   its value when it is in a row of headings.
    static func slots(in lines: [PageLine], isLabel: @escaping (String) -> Bool) -> [Slot] {
        let page = Page(lines: lines, isLabel: isLabel)
        var slots: [Slot] = []
        for index in lines.indices where lines[index].hasPlace {
            if let slot = page.inline(at: index) {
                slots.append(slot)
            } else if page.isKey(index) {
                if let value = page.rightNeighbor[index] {
                    // The cells of a row of headings are the keys of the columns, not of each
                    // other; a label is a key wherever it is.
                    if page.isLabel[index] || !(page.inHeadings[index] || page.inHeadings[value]) {
                        slots.append(Slot(key: index, value: .line(value), arrangement: .beside))
                    }
                } else if !page.inHeadings[index], let value = page.below(index) {
                    slots.append(Slot(key: index, value: .line(value), arrangement: .below))
                }
            }
        }
        return slots + page.columns()
    }

    /// Whether `text` is of the form of a key: short, with letters in it, and no digit. Nothing is
    /// said of which words: "Departamento" is one as much as "Phone" is.
    static func looksLikeKey(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ":："))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (1...longestKey).contains(trimmed.count) && !trimmed.contains(where: isDigit)
            && trimmed.contains(where: \.isLetter)
    }

    /// A digit of any script. The numerals of the Han script ("一") are letters here.
    private static func isDigit(_ character: Character) -> Bool {
        character.unicodeScalars.contains { $0.properties.numericType == .decimal }
    }

    /// Whether two lines share at least half of the height of the smaller one of the two.
    private static func isOnTheRow(_ first: CGRect, _ second: CGRect) -> Bool {
        let shared = min(first.maxY, second.maxY) - max(first.minY, second.minY)
        return shared >= 0.5 * min(first.height, second.height)
    }

    /// What is worked out once about the lines of a page, and what the arrangements ask of it.
    private struct Page {
        let lines: [PageLine]
        let isLabelText: (String) -> Bool
        let isLabel: [Bool]
        let isKeyLike: [Bool]
        /// The nearest line to the right, on the same row, for each line.
        let rightNeighbor: [Int?]
        /// Whether a line is a cell of a row of headings: a row of at least `fewestHeadings` lines
        /// that are all of the form of a key, and that is not a row of the cells of a table whose
        /// headings are the row above it.
        let inHeadings: [Bool]

        init(lines: [PageLine], isLabel: @escaping (String) -> Bool) {
            self.lines = lines
            isLabelText = isLabel
            self.isLabel = lines.map { $0.hasPlace && isLabel($0.text) }
            let keyLike = lines.map { $0.hasPlace && KeyValueLayout.looksLikeKey($0.text) }
            isKeyLike = keyLike
            rightNeighbor = lines.indices.map { Self.nearestRight(of: $0, in: lines) }
            let rows = lines.indices.map { index in
                lines.indices.filter {
                    lines[index].hasPlace && lines[$0].hasPlace
                        && isOnTheRow(lines[index].rect, lines[$0].rect)
                }
            }
            let ofKeys = lines.indices.map { index in
                keyLike[index] && rows[index].count >= fewestHeadings
                    && rows[index].allSatisfy { keyLike[$0] }
            }
            // The lines of a row have the same row, so it is asked once for all of them.
            var underKeys: [[Int]: Bool] = [:]
            inHeadings = lines.indices.map { index in
                guard ofKeys[index] else { return false }
                let row = rows[index]
                if let known = underKeys[row] { return !known }
                let under = Self.isUnderKeys(row, in: lines, ofKeys: ofKeys)
                underKeys[row] = under
                return !under
            }
        }

        /// Whether at least two lines of a row are each right under a line of a row of keys, no
        /// further down than two lines high, and where it is: the row is then a row of the cells
        /// of a table (a table of names, departments and e-mail addresses has no digit in it), and
        /// the row of keys above it is the one with the headings.
        private static func isUnderKeys(_ row: [Int], in lines: [PageLine], ofKeys: [Bool]) -> Bool
        {
            var inRow = [Bool](repeating: false, count: lines.count)
            for index in row { inRow[index] = true }
            let keys = lines.indices.filter { ofKeys[$0] && !inRow[$0] }
            var under = 0
            for index in row {
                let cell = lines[index].rect
                let isUnder = keys.contains { other in
                    let above = lines[other].rect
                    return above.maxY <= cell.minY + overlap
                        && cell.minY - above.maxY <= 2 * above.height
                        && min(cell.maxX, above.maxX) - max(cell.minX, above.minX) > 0
                }
                if isUnder { under += 1 }
                if under >= 2 { return true }
            }
            return false
        }

        func isKey(_ index: Int) -> Bool { isLabel[index] || isKeyLike[index] }

        /// The nearest line to the right of a line on its row, whatever it is. Of two that are as
        /// near, the first.
        private static func nearestRight(of index: Int, in lines: [PageLine]) -> Int? {
            let place = lines[index].rect
            guard !place.isEmpty else { return nil }
            var nearest: (index: Int, gap: CGFloat)?
            for (other, line) in lines.enumerated() where other != index && line.hasPlace {
                let gap = line.rect.minX - place.maxX
                guard gap >= -overlap, isOnTheRow(place, line.rect) else { continue }
                if gap < nearest?.gap ?? .infinity { nearest = (other, gap) }
            }
            return nearest?.index
        }

        /// The part of a line after its first colon, when what is before it is a key. The colon of
        /// an address of the web ("https://") is not between a key and a value.
        func inline(at index: Int) -> Slot? {
            let text = lines[index].text
            guard let colon = text.firstIndex(where: { ":：".contains($0) }) else { return nil }
            let key = String(text[..<colon])
            guard isLabelText(key) || KeyValueLayout.looksLikeKey(key) else { return nil }
            var start = text.index(after: colon)
            guard !text[start...].hasPrefix("//") else { return nil }
            var end = text.endIndex
            while start < end, text[start].isWhitespace { start = text.index(after: start) }
            while start < end, text[text.index(before: end)].isWhitespace {
                end = text.index(before: end)
            }
            guard start < end else { return nil }
            return Slot(
                key: index, value: .characters(line: index, range: start..<end),
                arrangement: .inline)
        }

        /// The line under a key that has none beside it: the nearest one that begins where the key
        /// begins, no further down than the height of the key, with nothing of its own beside it,
        /// and nearer to the key than to the line that comes after it, and than the line before
        /// the key is. The lines of a list that are all the same distance apart are not keys and
        /// values.
        func below(_ index: Int) -> Int? {
            let key = lines[index].rect
            guard let value = nearestAligned(key, excluding: index, direction: .down),
                value.gap <= key.height, rightNeighbor[value.index] == nil
            else { return nil }
            let gap = max(0, value.gap)
            if let next = nearestAligned(
                lines[value.index].rect, excluding: value.index, direction: .down),
                gap >= max(0, next.gap)
            {
                return nil
            }
            if let before = nearestAligned(key, excluding: index, direction: .up),
                gap >= max(0, before.gap)
            {
                return nil
            }
            return value.index
        }

        private enum Direction { case up, down }

        /// The nearest line under (or over) `rect`, with the gap between them, among the lines
        /// that begin where it begins (within its height).
        private func nearestAligned(
            _ rect: CGRect, excluding index: Int, direction: Direction
        ) -> (index: Int, gap: CGFloat)? {
            var nearest: (index: Int, gap: CGFloat)?
            for (other, line) in lines.enumerated() where other != index && line.hasPlace {
                let gap =
                    direction == .down
                    ? line.rect.minY - rect.maxY : rect.minY - line.rect.maxY
                guard gap >= -overlap, abs(line.rect.minX - rect.minX) <= rect.height else {
                    continue
                }
                if gap < nearest?.gap ?? .infinity { nearest = (other, gap) }
            }
            return nearest
        }

        /// The cells under each heading of a table: the lines that are under it where it is,
        /// down to the first gap that is more than two lines high. A cell belongs to the nearest
        /// row of headings that has one over it, and in that row to the one it is under most.
        func columns() -> [Slot] {
            let headings = lines.indices.filter { inHeadings[$0] }
            var cells: [Int: [Int]] = [:]
            for (index, line) in lines.enumerated() where line.hasPlace && !inHeadings[index] {
                var candidates: [(heading: Int, shared: CGFloat, distance: CGFloat)] = []
                for heading in headings {
                    let head = lines[heading].rect
                    let distance = line.rect.minY - head.maxY
                    let shared = min(line.rect.maxX, head.maxX) - max(line.rect.minX, head.minX)
                    if distance >= -overlap, shared > 0 {
                        candidates.append((heading, shared, distance))
                    }
                }
                guard let nearest = candidates.map(\.distance).min() else { continue }
                let row = candidates.filter {
                    $0.distance <= nearest + 0.5 * lines[$0.heading].rect.height
                }
                if let best = row.max(by: { $0.shared < $1.shared }) {
                    cells[best.heading, default: []].append(index)
                }
            }
            var slots: [Slot] = []
            for heading in headings {
                let column = (cells[heading] ?? []).sorted {
                    (lines[$0].rect.minY, $0) < (lines[$1].rect.minY, $1)
                }
                var bottom = lines[heading].rect.maxY
                var height = lines[heading].rect.height
                for cell in column {
                    let rect = lines[cell].rect
                    guard rect.minY - bottom <= 2 * height else { break }
                    slots.append(Slot(key: heading, value: .line(cell), arrangement: .column))
                    bottom = rect.maxY
                    height = rect.height
                }
            }
            return slots
        }
    }
}
