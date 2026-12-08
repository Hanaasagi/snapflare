import CoreGraphics
import Foundation

/// The values that the lines around them say are sensitive (F-103, ADR-029): the number beside
/// "手机号码", the name beside "联系人", the key under "Secret Key", the phones in the column of a
/// table that has "电话" at its head.
///
/// A page that is laid out as a table or a card has its keys in one place and its values in
/// another, and the recognizer reads each as a line of its own. The rules over the text of a line
/// cannot see the key of a value then; `KeyValueLayout` looks at the places of the lines instead,
/// and says which line is the value of which. What the value is, is then told by evidence, which
/// has to add up to enough (`Evidence`):
///
/// - the key is a label that says what the value is, and the value is of the form that the label
///   says (`SensitiveLabels`);
/// - or the key is no label, and the value as a whole is the name of a person;
/// - or the key is no label, and the characters of the value are those of a credential.
///
/// A heading of a column of a table, a tag at the other end of a card, a button and a place for a
/// value ("请输入姓名") are not values.
enum LabeledValues {
    /// The regions of the values that the lines of `lines` say are sensitive.
    ///
    /// - Parameters:
    ///   - frame: Where the picture the lines were read in is, in the points of the whole picture.
    ///   - bounds: The whole picture in points; regions are cut down to it.
    ///   - names: What tells whether a value is the name of a person. Without it, only the values
    ///     of keys that are labels of a name are names.
    static func regions(
        in lines: [any RecognizedLine], frame: CGRect, bounds: CGRect,
        names: any NameRecognizing = NoNames()
    ) -> [SensitiveRegion] {
        let page = lines.map { PageLine($0, frame: frame) }
        let slots = KeyValueLayout.slots(in: page) { SensitiveLabels.kind(of: $0) != nil }
        let judge = Judge(lines: lines, page: page, frame: frame, names: names)
        var candidates: [Candidate] = []
        var judgedColumns: Set<Int> = []
        for slot in slots {
            if slot.arrangement == .column {
                guard judgedColumns.insert(slot.key).inserted else { continue }
                candidates += judge.column(
                    slots.filter { $0.arrangement == .column && $0.key == slot.key })
            } else if let candidate = judge.candidate(of: slot) {
                candidates.append(candidate)
            }
        }
        return onePerValue(candidates).compactMap { judge.region(of: $0, within: bounds) }
    }

    /// One candidate for each value: a cell of a table may be the value of its heading and of the
    /// cell beside it, and the first of them says what it is. Every candidate has the same
    /// evidence, a place and one reason, so none has more of it than another.
    private static func onePerValue(_ candidates: [Candidate]) -> [Candidate] {
        var kept: [Candidate] = []
        for candidate in candidates where !kept.contains(where: { $0.value == candidate.value }) {
            kept.append(candidate)
        }
        return kept
    }

    /// A place with the kind of value that it is.
    private struct Candidate {
        let value: KeyValueLayout.Slot.Value
        let category: SensitiveCategory
    }

    private struct Judge {
        let lines: [any RecognizedLine]
        let page: [PageLine]
        let frame: CGRect
        let names: any NameRecognizing

        /// The evidence for the value of a slot, when there is enough of it.
        ///
        /// A key that is a label says what its value is, and only that: a value that is not of
        /// that form (a button, a place for a value) is left alone, whatever else it is. The
        /// other keys say nothing, and a value is a name or a credential by what it is.
        func candidate(of slot: KeyValueLayout.Slot) -> Candidate? {
            let key = keyText(of: slot)
            let text = text(of: slot.value)
            var evidence: Set<Evidence> = [.position]
            let category: SensitiveCategory
            if let kind = SensitiveLabels.kind(of: key) {
                guard SensitiveLabels.accepts(text, as: kind) else { return nil }
                evidence.insert(.hint)
                category = kind.category
            } else if names.isPersonalName(text), !names.isPersonalName(key) {
                // A name beside a name is two entries of a list, not a key and its value.
                evidence.insert(.person)
                category = .name
            } else if CredentialShape.looksLikeCredential(text) {
                evidence.insert(.shape)
                category = .secret
            } else {
                return nil
            }
            guard Evidence.suffices(evidence) else { return nil }
            return Candidate(value: slot.value, category: category)
        }

        /// The cells of a column that are values: when at least two of them are, and at least half.
        /// A table of two columns is a card whose labels are one column and whose values are the
        /// other, and the cells of the first would be taken for names if one was enough.
        func column(_ slots: [KeyValueLayout.Slot]) -> [Candidate] {
            let values = slots.compactMap { candidate(of: $0) }
            return values.count >= 2 && 2 * values.count >= slots.count ? values : []
        }

        func region(of candidate: Candidate, within bounds: CGRect) -> SensitiveRegion? {
            let rect: CGRect
            switch candidate.value {
            case .line(let index):
                rect = page[index].rect
            case .characters(let index, let range):
                let exact = lines[index].box(of: range).flatMap { $0.isEmpty ? nil : $0 }
                rect = exact.map { DetectionGeometry.points(of: $0, in: frame) } ?? page[index].rect
            }
            guard let grown = DetectionGeometry.grown(rect, within: bounds) else { return nil }
            return SensitiveRegion(rect: grown, categories: [candidate.category])
        }

        /// The text of the key: its line, or what comes before the colon when the value is in the
        /// line of the key.
        private func keyText(of slot: KeyValueLayout.Slot) -> String {
            let text = page[slot.key].text
            guard case .characters(_, let range) = slot.value else { return text }
            return String(text[..<range.lowerBound]).trimmingCharacters(
                in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ":：")))
        }

        private func text(of value: KeyValueLayout.Slot.Value) -> String {
            switch value {
            case .line(let index): page[index].text
            case .characters(let index, let range): String(page[index].text[range])
            }
        }
    }
}
