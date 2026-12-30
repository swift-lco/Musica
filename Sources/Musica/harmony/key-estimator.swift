import Foundation

public struct KeyEstimate: Sendable, Codable, Hashable {
    public let scale: Scale
    /// Correlation with the scale's profile, plus up to 0.6 for how much the
    /// bass treats the tonic as home, less 0.1 for a rare mode.
    public let score: Double
    /// Share of the sounding time spent on notes of the scale.
    public let coverage: Double
}

public struct KeySection: Sendable, Codable, Hashable {
    public let start: Double
    public let end: Double
    public let estimate: KeyEstimate
}

/// How long each of the twelve pitch classes sounds, and where the bass
/// comes to rest.
public struct PitchClassProfile: Sendable, Codable, Hashable {
    public private(set) var weights: [Double]
    /// Bass moves into each pitch class from the fifth above or from the
    /// semitone below. Scales that share all their notes differ only in this.
    public private(set) var resolutions: [Double]

    public init() {
        self.weights = Array(
            repeating: 0,
            count: 12
        )
        self.resolutions = weights
    }

    public init(
        melody: [NoteEvent],
        bass: [NoteEvent] = [],
        from start: Double = 0,
        to end: Double = .infinity
    ) {
        self.init()

        for note in melody {
            add(note.target, note, 1, start, end)
        }

        // The bass carries the root, so it counts at least as much.
        for note in bass {
            add(note.note, note, 1, start, end)
        }

        for (note, next) in zip(bass, bass.dropFirst())
        where next.start >= start && next.start < end {
            let step = PitchClass(
                note.note.value - next.note.value
            ).semitone

            if step == 7 || step == 11 {
                resolutions[next.note.pitchClass.semitone] += 1
            }
        }
    }

    public mutating func add(
        _ pitchClass: PitchClass,
        weight: Double
    ) {
        weights[pitchClass.semitone] += weight
    }

    private mutating func add(
        _ sounding: MidiNote,
        _ note: NoteEvent,
        _ share: Double,
        _ start: Double,
        _ end: Double
    ) {
        let overlap = min(end, note.end) - max(start, note.start)

        if overlap > 0 {
            // One long held note should not outvote a phrase.
            add(sounding.pitchClass, weight: share * min(overlap, 1))
        }
    }

    /// Share of the bass resolutions that land on the pitch class.
    public func pull(
        of pitchClass: PitchClass
    ) -> Double {
        let all = resolutions.reduce(0, +)

        return all > 0
            ? resolutions[pitchClass.semitone] / all
            : 0
    }

    public var total: Double {
        weights.reduce(0, +)
    }
}

public struct KeyEstimator: Sendable {
    public init() {}

    /// Every scale, best first.
    public func estimates(
        _ profile: PitchClassProfile
    ) -> [KeyEstimate] {
        guard profile.total > 0 else {
            return []
        }

        return (0..<12).flatMap { tonic in
            Scale.Mode.allCases.map { mode in
                estimate(
                    Scale(
                        tonic: PitchClass(tonic),
                        mode: mode
                    ),
                    profile
                )
            }
        }.sorted {
            $0.score > $1.score
        }
    }

    /// The key through time. A change must hold up against `loyalty`, the
    /// correlation another key has to win by, so passing notes do not count.
    public func sections(
        melody: [NoteEvent],
        bass: [NoteEvent] = [],
        window: Double = 16,
        step: Double = 2,
        loyalty: Double = 0.5
    ) -> [KeySection] {
        let end = (melody + bass).map(\.end).max() ?? 0

        guard end > 0 else {
            return []
        }

        let centers = stride(from: step / 2, to: end, by: step).map { $0 }
        let scales = (0..<12).flatMap { tonic in
            Scale.Mode.allCases.map {
                Scale(tonic: PitchClass(tonic), mode: $0)
            }
        }
        // One home note holds a piece together, so its pull counts everywhere.
        let whole = PitchClassProfile(
            melody: melody,
            bass: bass
        )
        let rows = centers.map { center -> [Double] in
            let profile = PitchClassProfile(
                melody: melody,
                bass: bass,
                from: center - window / 2,
                to: center + window / 2
            )

            return scales.map {
                estimate($0, profile).score + whole.pull(of: $0.tonic)
            }
        }
        var totals = rows[0]
        var origins: [[Int]] = []

        for row in rows.dropFirst() {
            let leader = totals.indices.max { totals[$0] < totals[$1] } ?? 0
            let origin = totals.indices.map {
                totals[$0] >= totals[leader] - loyalty ? $0 : leader
            }

            totals = totals.indices.map { index in
                max(totals[index], totals[leader] - loyalty) + row[index]
            }
            origins.append(origin)
        }

        var path = [
            totals.indices.max { totals[$0] < totals[$1] } ?? 0
        ]

        for origin in origins.reversed() {
            path.insert(origin[path[0]], at: 0)
        }

        var sections: [KeySection] = []
        var first = 0

        for index in path.indices
        where index == path.count - 1 || path[index + 1] != path[index] {
            let from = first == 0 ? 0 : Double(first) * step
            let to = index == path.count - 1 ? end : Double(index + 1) * step

            sections.append(
                KeySection(
                    start: from,
                    end: to,
                    estimate: estimate(
                        scales[path[index]],
                        PitchClassProfile(
                            melody: melody,
                            bass: bass,
                            from: from,
                            to: to
                        )
                    )
                )
            )
            first = index + 1
        }

        return sections
    }
}

private extension KeyEstimator {
    func estimate(
        _ scale: Scale,
        _ profile: PitchClassProfile
    ) -> KeyEstimate {
        let expected = (0..<12).map { semitone -> Double in
            switch scale.degree(of: PitchClass(semitone)) {
            case 0:
                return 6

            case 7:
                return 4.5

            case let degree where !scale.mode.steps.contains(degree):
                // The flat fifth is an ordinary colour in minor lead playing.
                return degree == 6 && scale.mode.isMinor ? 1 : 0

            case 3, 4:
                return 4

            case let degree where scale.mode.pentatonic.contains(degree):
                return 3.5

            default:
                return 2.5
            }
        }
        let inside = (0..<12).reduce(0) { sum, semitone in
            sum + (scale.contains(PitchClass(semitone)) ? profile.weights[semitone] : 0)
        }

        return KeyEstimate(
            scale: scale,
            score: correlation(expected, profile.weights)
                + 0.6 * profile.pull(of: scale.tonic)
                - (scale.mode.isRare ? 0.1 : 0),
            coverage: profile.total > 0 ? inside / profile.total : 0
        )
    }

    func correlation(
        _ lhs: [Double],
        _ rhs: [Double]
    ) -> Double {
        let left = lhs.reduce(0, +) / Double(lhs.count)
        let right = rhs.reduce(0, +) / Double(rhs.count)
        var product = 0.0
        var first = 0.0
        var second = 0.0

        for (a, b) in zip(lhs, rhs) {
            product += (a - left) * (b - right)
            first += (a - left) * (a - left)
            second += (b - right) * (b - right)
        }

        let scale = (first * second).squareRoot()

        return scale > 0 ? product / scale : 0
    }
}
