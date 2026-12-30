import Foundation

/// Reads a recording in several ways and, wherever two readings differ, keeps
/// the one whose notes explain the recording better, until none does.
public struct LineRefiner: Sendable {
    public struct Weights: Sendable, Hashable {
        /// Fit a stretch of silence is credited with: a note has to do better.
        public var silence: Double
        /// Price, in seconds of fit, of a stroke no note starts at.
        public var missed: Double
        /// Price of a note that starts where nothing new sounds.
        public var unheard: Double
        /// Price of any note, so that detail has to earn its place.
        public var note: Double
        /// What a new reading must win by to replace the old one.
        public var margin: Double

        public init(
            silence: Double = 0.25,
            missed: Double = 0.03,
            unheard: Double = 0.03,
            note: Double = 0.008,
            margin: Double = 0.03
        ) {
            self.silence = silence
            self.missed = missed
            self.unheard = unheard
            self.note = note
            self.margin = margin
        }
    }

    /// A stretch where another reading was better.
    public struct Change: Sendable, Hashable {
        public let start: Double
        public let end: Double
        public let before: [NoteEvent]
        public let after: [NoteEvent]
        public let gain: Double
    }

    public struct Result: Sendable {
        public let notes: [NoteEvent]
        public let changes: [Change]
        public let rounds: Int
    }

    public let weights: Weights

    public init(
        weights: Weights = .init()
    ) {
        self.weights = weights
    }

    public func refine(
        _ notes: [NoteEvent],
        readings: [[NoteEvent]],
        evidence: LineEvidence
    ) -> Result {
        var current = notes
        var changes: [Change] = []
        var rounds = 0

        // A note most readings hear stays, and one that hardly any hears does
        // not come in, whatever a single stretch would gain by it.
        func isSound(
            _ old: [NoteEvent],
            _ new: [NoteEvent]
        ) -> Bool {
            old.allSatisfy { note in
                new.contains { $0.matches(note) }
                    || note.agreement(among: readings) < 0.65
            } && new.allSatisfy { note in
                old.contains { $0.matches(note) }
                    || note.agreement(among: readings) >= 0.4
            }
        }

        while rounds < 6 {
            var isBetter = false

            for reading in readings {
                for (start, end) in differences(current, reading, duration: evidence.duration) {
                    let old = current.filter { inside($0, start, end) }
                    let new = reading.filter { inside($0, start, end) }
                    let gain = score(new, from: start, to: end, evidence: evidence)
                        - score(old, from: start, to: end, evidence: evidence)

                    guard gain > weights.margin,
                          isSound(old, new) else {
                        continue
                    }

                    current = (current.filter { !inside($0, start, end) } + new)
                        .sorted { $0.start < $1.start }
                    changes.append(
                        Change(
                            start: start,
                            end: end,
                            before: old,
                            after: new,
                            gain: gain
                        )
                    )
                    isBetter = true
                }
            }

            guard isBetter else {
                break
            }

            rounds += 1
        }

        return Result(
            notes: current,
            changes: changes,
            rounds: rounds
        )
    }

    /// How well notes explain a stretch, in seconds of perfect fit.
    public func score(
        _ notes: [NoteEvent],
        from: Double,
        to: Double,
        evidence: LineEvidence
    ) -> Double {
        let first = evidence.frame(at: from)
        let last = evidence.frame(at: to)
        var sum = 0.0
        var index = 0

        for frame in first..<max(first, last) {
            let time = Double(frame) * evidence.hop

            while index < notes.count,
                  notes[index].end <= time {
                index += 1
            }

            let fit: Double

            if index < notes.count,
               notes[index].start <= time {
                fit = evidence.fit(
                    pitch: notes[index].pitch(at: time),
                    frame: frame
                )
            } else {
                fit = weights.silence
            }

            sum += fit * evidence.level(frame: frame) * evidence.hop
        }

        // Every stroke belongs to at most one note, and the other way round.
        let strokes = evidence.strokes.filter {
            $0.time >= from - 0.03 && $0.time < to - 0.03
        }
        var free = Set(strokes.indices)

        for note in notes {
            let nearest = free.min {
                abs(strokes[$0].time - note.start) < abs(strokes[$1].time - note.start)
            }

            if let nearest,
               abs(strokes[nearest].time - note.start) <= 0.045 {
                free.remove(nearest)
            } else {
                sum -= weights.unheard
            }
        }

        sum -= free.reduce(0) {
            $0 + weights.missed * min(1.5, strokes[$1].strength)
        }

        return sum - weights.note * Double(notes.count)
    }
}

private extension LineRefiner {
    func inside(
        _ note: NoteEvent,
        _ start: Double,
        _ end: Double
    ) -> Bool {
        let middle = note.start + note.duration / 2

        return middle >= start && middle < end
    }

    /// Stretches between moments where neither reading has a note sounding
    /// on, and in which the two do not say the same.
    func differences(
        _ one: [NoteEvent],
        _ other: [NoteEvent],
        duration: Double
    ) -> [(Double, Double)] {
        let slack = 0.02
        let starts = (one + other).map(\.start) + (one + other).map(\.end)
        let cuts = Set(starts).filter { time in
            (one + other).allSatisfy { note in
                time <= note.start + slack || time >= note.end - slack
            }
        }.sorted()
        // Cuts closer than the slack are one moment.
        let edges = cuts.reduce(into: [0.0]) { edges, time in
            if time - edges[edges.count - 1] > slack * 2 {
                edges.append(time)
            }
        } + [duration]

        return zip(edges, edges.dropFirst()).filter { start, end in
            let left = one.filter { inside($0, start, end) }
            let right = other.filter { inside($0, start, end) }

            return left.count != right.count
                || zip(left, right).contains { $0.note != $1.note || abs($0.start - $1.start) > slack }
        }
    }
}

extension NoteEvent {
    /// Share of readings that hear this note.
    func agreement(
        among readings: [[NoteEvent]]
    ) -> Double {
        readings.isEmpty
            ? 0
            : Double(
                readings.count { $0.contains { $0.matches(self) } }
            ) / Double(readings.count)
    }
}

public extension NoteEvent {
    /// The pitch that sounds at a moment of the recording.
    func pitch(
        at time: Double
    ) -> Double {
        guard !curve.isEmpty,
              duration > 0 else {
            return Double(note.value)
        }

        let index = Int((time - start) / duration * Double(curve.count))

        return curve[min(curve.count - 1, max(0, index))]
    }
}

public extension NoteTranscriber {
    /// Other ways to read the same recording: quicker, slower, more and less
    /// willing to hear a new stroke or a quiet note.
    static func readings(
        samples: [Float],
        sampleRate: Int,
        tracking: PitchTrackingOptions
    ) throws -> [[NoteEvent]] {
        var readings: [[NoteEvent]] = []

        for (window, silence, leap) in [
            (0.046, 0.42, 0.8),
            (0.046, 0.3, 0.5),
            (0.058, 0.36, 0.6),
            (0.07, 0.3, 0.5),
            (0.095, 0.42, 0.8),
        ] {
            var options = tracking

            options.window = window * tracking.window / 0.07
            options.silence = silence
            options.leap = leap

            let track = try PitchTracker(
                options: options
            ).track(
                samples: samples,
                sampleRate: sampleRate
            )

            for strike in [3.5, 6.0, 9.0] {
                readings.append(
                    NoteTranscriber(
                        options: .init(
                            shortest: 0.034,
                            strike: strike
                        )
                    ).transcribe(track)
                )
            }
        }

        return readings
    }
}
