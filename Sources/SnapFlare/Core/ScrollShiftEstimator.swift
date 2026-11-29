/// What the comparison of two frames of a scrolling capture says about how far the page moved.
enum ScrollShift: Equatable, Sendable {
    /// The page did not move.
    case unchanged
    /// The page moved by this many rows: positive when the window now shows a part of the page
    /// further down, negative when it shows a part further up.
    case moved(Int)
    /// The frames cannot be put together safely.
    case unmatched(ScrollMismatch)
}

/// Why two frames were not put together.
enum ScrollMismatch: Equatable, Sendable {
    /// The frames have different sizes, for example because the window was resized.
    case differentSize
    /// Too little in the frames stands out to tell how far the page moved: a blank page, say.
    case tooLittleDetail
    /// Nothing fits: the page moved by more than the frames have in common, or it changed.
    case noMatch
    /// More than one distance fits equally well, as on a page that repeats itself.
    case ambiguous
    /// The new part of the page would not touch what has been captured.
    case gap
}

/// Finds out how far the page moved between two frames.
protocol ScrollShiftEstimating: Sendable {
    /// The movement of the page from `anchor` to `frame`, which have the same size. The rows that
    /// `bands` say did not move are left out of the search.
    func estimate(from anchor: ScrollProbe, to frame: ScrollProbe, bands: ScrollBands)
        -> ScrollShift
}

/// The search for the distance that the page moved, in whole rows.
///
/// The rows with something in them (text, lines, images; not plain rows) of the first frame are
/// compared with the rows of the second frame that would show the same part of the page, for every
/// distance that leaves enough of the frames in common. The frame is cut into three groups of
/// columns, and the distance that fits is the one that fits in most of them: something that does
/// not move with the page, such as a side bar, or something that changes by itself, such as a
/// video, can spoil a third of the frame without spoiling the search.
///
/// The search looks at some of the rows to be quick, and then looks again, with every row, at the
/// distances that came out best and at the ones next to them: the rows that were picked may not
/// be the ones that tell a distance from its neighbor, and a row more or less is a wrong picture.
///
/// A distance is only used when it fits well and nothing else fits nearly as well. When in doubt
/// the answer is that the frames do not match, because a picture that is not put together is a
/// problem that the user can fix by scrolling back, and one that is put together wrongly is not.
struct ScrollShiftEstimator: ScrollShiftEstimating {
    /// How much a row must vary, from its darkest to its lightest pixel, to count as having
    /// something in it.
    var textureContrast = 24
    /// The most rows that a group of columns looks at for every distance while it searches.
    var samplesPerGroup = 24
    /// The fewest rows a group needs for a distance to have a say. This also sets how much of the
    /// frames must be in common, and with `samplesPerGroup` it is about a quarter to a third.
    var minimumVotes = 8
    /// The most that one row adds to the score of a distance, as a mean difference of gray values
    /// from 0 to 255, so that rows that changed on their own do not decide between distances.
    var rowErrorCap = 24.0
    /// The most that the best distance may be off to be used, as a mean difference after the worst
    /// third of the rows are left out: a highlight under the mouse is no reason to doubt it.
    var acceptableError = 6.0
    /// The share of the rows, the worst ones, that is left out for `acceptableError`.
    var outlierShare = 1.0 / 3.0
    /// How close the two frames must be, as a mean difference, to be the same frame.
    var sameFrameError = 0.5
    /// How much worse than the best a second distance may be, as a mean difference, before the
    /// best is no longer the only answer.
    var ambiguityMargin = 1.0
    /// Distances closer than this are neighbors: they are looked at together, and the best must be
    /// told from its neighbors with `neighborMargin`, not with `ambiguityMargin`.
    var distinctDistance = 3
    /// How much worse than the best a neighbor must fit, as a mean difference, for the best to be
    /// told from it. A page that does not tell the two apart does not tell how far it moved.
    var neighborMargin = 0.25
    /// How many distinct distances of the search are looked at again, with every row, together
    /// with their neighbors.
    var verifiedCandidates = 3

    func estimate(from anchor: ScrollProbe, to frame: ScrollProbe, bands: ScrollBands)
        -> ScrollShift
    {
        guard anchor.width == frame.width, anchor.height == frame.height else {
            return .unmatched(.differentSize)
        }
        if anchor.pixels == frame.pixels { return .unchanged }
        let top = bands.top
        let bottom = anchor.height - bands.bottom
        guard bottom - top >= 2 * minimumVotes else { return .unmatched(.tooLittleDetail) }
        return anchor.pixels.withUnsafeBufferPointer { first in
            frame.pixels.withUnsafeBufferPointer { second in
                ShiftSearch(
                    anchor: first, frame: second, width: anchor.width, top: top, bottom: bottom,
                    settings: self
                ).run()
            }
        }
    }
}

/// How well a distance fits, as mean differences of gray values.
private struct Fit {
    /// With every row counting for at most the cap: this puts the distances in order.
    let ranking: Double
    /// Without the worst rows: this says whether the best distance is good enough.
    let robust: Double
    /// How many groups of columns had rows enough to say anything.
    let voters: Int
}

private struct ShiftSearch {
    let anchor: UnsafeBufferPointer<UInt8>
    let frame: UnsafeBufferPointer<UInt8>
    let width: Int
    /// The rows of the frames that moved: `top..<bottom`.
    let top: Int
    let bottom: Int
    let settings: ScrollShiftEstimator
    /// The columns of the groups.
    let groups: [Range<Int>]

    init(
        anchor: UnsafeBufferPointer<UInt8>, frame: UnsafeBufferPointer<UInt8>, width: Int, top: Int,
        bottom: Int, settings: ScrollShiftEstimator
    ) {
        self.anchor = anchor
        self.frame = frame
        self.width = width
        self.top = top
        self.bottom = bottom
        self.settings = settings
        let count = width >= 12 ? 3 : 1
        groups = (0..<count).map { width * $0 / count..<width * ($0 + 1) / count }
    }

    func run() -> ScrollShift {
        let textured = groups.map { texturedRows(in: $0) }
        if textured.allSatisfy({ $0.isEmpty }) { return plainFrames() }

        if let fit = fit(shift: 0, rows: textured, minimum: 1),
            fit.ranking <= settings.sameFrameError
        {
            return .unchanged
        }

        let sampled = textured.map { Self.evenly($0, count: settings.samplesPerGroup) }
        var candidates: [(shift: Int, score: Double)] = []
        for shift in -(bottom - top - 1)...(bottom - top - 1) {
            if let score = searchScore(shift: shift, sampled: sampled) {
                candidates.append((shift, score))
            }
        }
        guard !candidates.isEmpty else { return .unmatched(.tooLittleDetail) }
        candidates.sort { $0.score < $1.score }

        // The rows that were picked for the search may not be the ones that tell a distance from
        // its neighbor. So the best distances of the search, and the ones next to them, are looked
        // at again with every row, and the best of those is the answer.
        var seeds: [Int] = []
        for candidate in candidates {
            if seeds.allSatisfy({ abs($0 - candidate.shift) >= settings.distinctDistance }) {
                seeds.append(candidate.shift)
                if seeds.count == settings.verifiedCandidates { break }
            }
        }
        let reach = settings.distinctDistance - 1
        // How many groups of columns could compare each distance that was looked at: 0 if none.
        var voters: [Int: Int] = [:]
        var fits: [(shift: Int, fit: Fit)] = []
        func look(around shift: Int) {
            for near in shift - reach...shift + reach where voters[near] == nil {
                let found = fit(shift: near, rows: textured, minimum: settings.minimumVotes)
                voters[near] = found?.voters ?? 0
                if let found { fits.append((near, found)) }
            }
        }
        for seed in seeds { look(around: seed) }
        guard var best = Self.best(of: fits) else { return .unmatched(.tooLittleDetail) }
        // A neighbor can fit better than the best, and has neighbors of its own.
        while true {
            look(around: best.shift)
            guard let better = Self.best(of: fits), better.shift != best.shift else { break }
            best = better
        }

        guard best.fit.robust <= settings.acceptableError else { return .unmatched(.noMatch) }
        // The scores of two distances are only alike if the same groups of columns made them. At
        // the edge of what the frames have in common a neighbor may have too few rows in a group,
        // and be left out for it, while the best is not: the wrong one could win by default.
        for near in best.shift - reach...best.shift + reach where near != best.shift {
            if voters[near] != best.fit.voters { return .unmatched(.ambiguous) }
        }
        let ambiguous = fits.contains { other in
            let apart = abs(other.shift - best.shift)
            guard apart > 0 else { return false }
            let margin =
                apart < settings.distinctDistance
                ? settings.neighborMargin : settings.ambiguityMargin
            return other.fit.ranking <= best.fit.ranking + margin
        }
        if ambiguous { return .unmatched(.ambiguous) }
        return best.shift == 0 ? .unchanged : .moved(best.shift)
    }

    /// The distance that fits best. Two that fit equally well are neighbors or rivals, and either
    /// way the answer is that the frames do not match, so it does not matter which one is first.
    private static func best(of fits: [(shift: Int, fit: Fit)]) -> (shift: Int, fit: Fit)? {
        fits.min { $0.fit.ranking < $1.fit.ranking }
    }

    /// Frames with nothing in them to search with: they are the same if they are plain in the same
    /// way, and cannot be told otherwise.
    private func plainFrames() -> ScrollShift {
        var sum = 0
        for row in top..<bottom {
            sum += difference(anchorRow: row, frameRow: row, columns: 0..<width)
        }
        let mean = Double(sum) / Double((bottom - top) * width)
        return mean <= ScrollBands.tolerance ? .unchanged : .unmatched(.tooLittleDetail)
    }

    // MARK: Rows

    /// The rows of the first frame, in the moving part, that have something in them in `columns`.
    private func texturedRows(in columns: Range<Int>) -> [Int] {
        var rows: [Int] = []
        for row in top..<bottom {
            var lowest = 255
            var highest = 0
            // Plain loops: this runs for every row, and the debug build is slow with iterators.
            var index = row * width + columns.lowerBound
            let end = row * width + columns.upperBound
            while index < end {
                let value = Int(anchor[index])
                if value < lowest { lowest = value }
                if value > highest { highest = value }
                index += 1
            }
            if highest - lowest >= settings.textureContrast { rows.append(row) }
        }
        return rows
    }

    /// At most `count` of the sorted `rows`, spread evenly.
    private static func evenly(_ rows: [Int], count: Int) -> [Int] {
        guard rows.count > count else { return rows }
        return (0..<count).map { rows[$0 * rows.count / count] }
    }

    /// The sum of the differences between two rows, in `columns`.
    @inline(__always)
    private func difference(anchorRow: Int, frameRow: Int, columns: Range<Int>) -> Int {
        var first = anchorRow * width + columns.lowerBound
        var second = frameRow * width + columns.lowerBound
        let end = first + columns.count
        var sum = 0
        while first < end {
            let delta = Int(anchor[first]) - Int(frame[second])
            sum += delta < 0 ? -delta : delta
            first += 1
            second += 1
        }
        return sum
    }

    /// The rows of the first frame that have a row of the second to be compared with when the
    /// page moved by `shift`: row `r` of the first frame shows what row `r - shift` of the second
    /// shows. Both are inside the moving part. Empty when the frames have nothing in common at that
    /// distance, which the neighbors of a distance at the edge can be if `minimumVotes` is small.
    private func comparable(shift: Int) -> Range<Int> {
        let first = max(top, top + shift)
        return first..<max(first, min(bottom, bottom + shift))
    }

    /// The positions in the sorted `rows` of the rows that are in `range`.
    private func positions(of range: Range<Int>, in rows: [Int]) -> Range<Int> {
        func first(atLeast value: Int) -> Int {
            var low = 0
            var high = rows.count
            while low < high {
                let middle = (low + high) / 2
                if rows[middle] < value { low = middle + 1 } else { high = middle }
            }
            return low
        }
        return first(atLeast: range.lowerBound)..<first(atLeast: range.upperBound)
    }

    // MARK: Scores

    /// The score of a distance from the scores of the groups: the one that most of them agree
    /// with. Groups with too few rows to compare abstain.
    private static func combine(_ scores: [Double]) -> Double? {
        switch scores.count {
        case 0: return nil
        case 1: return scores[0]
        case 2: return max(scores[0], scores[1])
        default: return scores.sorted()[scores.count / 2]
        }
    }

    /// The score of `shift` for the search: only the rows that were picked.
    private func searchScore(shift: Int, sampled: [[Int]]) -> Double? {
        let comparable = comparable(shift: shift)
        var scores: [Double] = []
        for (group, columns) in groups.enumerated() {
            let rows = sampled[group]
            let used = positions(of: comparable, in: rows)
            guard used.count >= settings.minimumVotes else { continue }
            let cap = Int(settings.rowErrorCap) * columns.count
            var sum = 0
            for index in used {
                let row = rows[index]
                sum += min(difference(anchorRow: row, frameRow: row - shift, columns: columns), cap)
            }
            scores.append(Double(sum) / Double(used.count * columns.count))
        }
        return Self.combine(scores)
    }

    /// How well `shift` fits, with every row that has something in it. Groups with fewer than
    /// `minimum` rows to compare abstain.
    private func fit(shift: Int, rows: [[Int]], minimum: Int) -> Fit? {
        let comparable = comparable(shift: shift)
        var rankings: [Double] = []
        var robusts: [Double] = []
        for (group, columns) in groups.enumerated() {
            let used = positions(of: comparable, in: rows[group])
            guard used.count >= minimum, !used.isEmpty else { continue }
            var errors = used.map { index -> Double in
                let row = rows[group][index]
                let sum = difference(anchorRow: row, frameRow: row - shift, columns: columns)
                return Double(sum) / Double(columns.count)
            }
            rankings.append(
                errors.reduce(0) { $0 + min($1, settings.rowErrorCap) } / Double(errors.count))
            errors.sort()
            let kept = errors.count - Int(Double(errors.count) * settings.outlierShare)
            robusts.append(errors[..<kept].reduce(0, +) / Double(kept))
        }
        guard let ranking = Self.combine(rankings), let robust = Self.combine(robusts) else {
            return nil
        }
        return Fit(ranking: ranking, robust: robust, voters: rankings.count)
    }
}
