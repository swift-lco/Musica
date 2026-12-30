import Foundation

/// Turns a pitch track into notes with their bends, vibrato and slides.
public struct NoteTranscriber: Sendable {
    public struct Options: Sendable, Hashable {
        /// Anything shorter is a transition, not a note.
        public var shortest: Double
        /// Rise in decibels that counts as striking the same pitch again.
        public var strike: Double
        /// Semitones a note must travel to be a bend.
        public var bend: Double
        /// Mean evidence below which a note is noise.
        public var weakest: Double
        /// Widest bend a hand makes, in semitones. Beyond it is a slide.
        public var reach: Double

        public init(
            shortest: Double = 0.045,
            strike: Double = 6,
            bend: Double = 0.7,
            weakest: Double = 0.35,
            reach: Double = 3.8
        ) {
            self.shortest = shortest
            self.strike = strike
            self.bend = bend
            self.weakest = weakest
            self.reach = reach
        }
    }

    public let options: Options

    public init(
        options: Options = .init()
    ) {
        self.options = options
    }

    public func transcribe(
        _ track: PitchTrack
    ) -> [NoteEvent] {
        let pieces = rejoined(
            corrected(
                pieces(of: track),
                in: track
            ),
            in: track
        ).filter {
            strength(of: $0, in: track) >= options.weakest
        }
        var notes: [NoteEvent] = []
        var passing: [Piece] = []

        for piece in pieces {
            guard Double(piece.values.count) * track.hop >= options.shortest else {
                passing.append(
                    piece
                )
                continue
            }

            if let last = notes.last,
               let slid = slide(
                from: last,
                through: passing,
                to: piece,
                hop: track.hop
               ) {
                notes[notes.count - 1] = slid
            }

            passing = []
            notes.append(
                event(
                    piece,
                    after: notes.last,
                    in: track
                )
            )
        }

        return withoutStrays(notes)
    }
}

private struct Piece {
    var first: Int
    var values: [Double]

    var end: Int {
        first + values.count
    }

    var median: Double {
        values.sorted()[values.count / 2]
    }
}

private extension NoteTranscriber {
    /// Splits the track at silence, at jumps and at new strikes.
    func pieces(
        of track: PitchTrack
    ) -> [Piece] {
        let frames = track.frames
        let settle = max(
            2,
            Int(0.07 / track.hop)
        )
        var pieces: [Piece] = []
        var current: Piece?

        func close() {
            if let piece = current {
                pieces.append(piece)
            }

            current = nil
        }

        for index in frames.indices {
            guard let pitch = frames[index].pitch else {
                close()
                continue
            }

            if let piece = current {
                let last = piece.values[piece.values.count - 1]
                let ahead = index + 1 < frames.count
                    ? frames[index + 1].pitch ?? pitch
                    : pitch
                let jumped = abs(pitch - last) > 0.6
                    || (abs(ahead - last) > 0.9 && abs(pitch - last) > 0.35)
                let stepped = isStep(
                    at: index,
                    in: frames
                ) && piece.values.count > 2
                // A bend gets louder on its way up; that is not a new strike.
                let still = abs(
                    pitch - piece.values[max(0, piece.values.count - 3)]
                ) < 0.3
                let struck = still
                    && piece.values.count >= settle
                    && frames[index].rise >= options.strike
                    && frames[index].rise >= (index + 1 < frames.count ? frames[index + 1].rise : 0)

                if jumped || stepped || struck {
                    close()
                }
            }

            if current == nil {
                current = Piece(
                    first: index,
                    values: []
                )
            }

            current?.values.append(
                pitch
            )
        }

        close()

        return pieces
    }

    /// A level, a move of at most four frames, and a level again: a fretted
    /// step. A bend takes longer and vibrato never levels out.
    func isStep(
        at index: Int,
        in frames: [PitchTrack.Frame]
    ) -> Bool {
        guard index >= 3,
              index + 5 < frames.count else {
            return false
        }

        let values = frames[index - 3...index + 5].compactMap(\.pitch)

        guard values.count == 9 else {
            return false
        }

        // Cut at the steepest frame only, so one step is one cut.
        let travel = abs(values[6] - values[2])
        let steepest = abs(values[3] - values[2])

        return travel > 0.75
            && abs(values[2] - values[0]) < 0.25
            && abs(values[8] - values[6]) < 0.25
            && steepest >= 0.12
    }

    /// Moves a short stray back when an octave shift makes it run on from the
    /// note before it into the note after it.
    func corrected(
        _ pieces: [Piece],
        in track: PitchTrack
    ) -> [Piece] {
        var pieces = pieces

        for index in pieces.indices.dropFirst().dropLast() {
            let before = pieces[index - 1]
            let after = pieces[index + 1]
            let piece = pieces[index]

            guard Double(piece.values.count) * track.hop < 0.35,
                  before.end >= piece.first - 2,
                  piece.end >= after.first - 2 else {
                continue
            }

            for shift in [-12.0, 12.0]
            where abs(piece.values[0] + shift - before.values[before.values.count - 1]) < 1.3
                && abs(piece.values[piece.values.count - 1] + shift - after.values[0]) < 1.3 {
                pieces[index].values = piece.values.map { $0 + shift }
            }
        }

        // Rejoin what the correction made continuous again.
        return pieces.reduce(into: []) { joined, piece in
            if let last = joined.last,
               last.end == piece.first,
               abs(last.values[last.values.count - 1] - piece.values[0]) < 0.6,
               track.frames[piece.first].rise < options.strike {
                joined[joined.count - 1].values += piece.values
            } else {
                joined.append(piece)
            }
        }
    }

    /// Wide vibrato snaps between its two heights, which reads as jumps. A run
    /// that swings back and forth without a new strike is one shaken note.
    func rejoined(
        _ pieces: [Piece],
        in track: PitchTrack
    ) -> [Piece] {
        var result: [Piece] = []
        var index = 0

        while index < pieces.count {
            var piece = pieces[index]
            var next = index + 1
            var direction = 0.0
            var swings = 0
            var values = piece.values

            while next < pieces.count {
                let candidate = pieces[next]
                let jump = candidate.values[0] - values[values.count - 1]
                let inner = next + 1 < pieces.count
                    && pieces[next + 1].first == candidate.end
                let joined = values + candidate.values
                let sorted = joined.sorted()

                guard candidate.first == piece.first + values.count,
                      abs(jump) < 1.7,
                      direction == 0 || jump * direction < 0,
                      sorted[sorted.count - 1] - sorted[0] <= options.reach,
                      !inner || swings > 0 || Double(candidate.values.count) * track.hop < 0.17,
                      track.frames[candidate.first].rise < options.strike else {
                    break
                }

                values = joined
                direction = jump
                swings += 1
                next += 1

                if Double(candidate.values.count) * track.hop >= 0.17 {
                    break
                }
            }

            let inner = pieces[min(index + 1, next)..<max(index + 1, next - 1)]
            let shaken = inner.count(where: isShaken)

            if swings >= 2,
               shaken * 2 >= inner.count {
                piece.values = values
                index = next
            } else {
                index += 1
            }

            result.append(piece)
        }

        return result
    }

    /// Notes level out on a semitone. The crests and troughs of vibrato are
    /// round, or lie between two notes.
    func isShaken(
        _ piece: Piece
    ) -> Bool {
        let core = piece.values.count > 4
            ? piece.values.dropFirst().dropLast().sorted()
            : piece.values.sorted()
        let median = core[core.count / 2]

        return core[core.count - 1] - core[0] >= 0.3
            || abs(median - median.rounded()) > 0.2
    }

    /// Drops a short blip far from the notes on both sides of it: string noise
    /// or another instrument.
    func withoutStrays(
        _ notes: [NoteEvent]
    ) -> [NoteEvent] {
        notes.enumerated().filter { index, note in
            guard note.duration < 0.2,
                  index > 0,
                  index + 1 < notes.count else {
                return true
            }

            let before = notes[index - 1].target.value - note.note.value
            let after = notes[index + 1].note.value - note.note.value

            return min(abs(before), abs(after)) <= 9
                || before * after < 0
        }.map(\.element)
    }

    func strength(
        of piece: Piece,
        in track: PitchTrack
    ) -> Double {
        track.frames[piece.first..<piece.end].reduce(0) {
            $0 + $1.strength
        } / Double(piece.values.count)
    }

    /// Quick fragments that run one way between two notes are a slide.
    func slide(
        from note: NoteEvent,
        through passing: [Piece],
        to piece: Piece,
        hop: Double
    ) -> NoteEvent? {
        guard passing.count >= 2,
              let first = note.curve.last,
              Double(piece.first) * hop - note.end < 0.35 else {
            return nil
        }

        let path = [first] + passing.map(\.median) + [piece.values[0]]
        let steps = zip(path.dropFirst(), path).map { $0 - $1 }

        guard steps.allSatisfy({ $0 > -0.3 }) || steps.allSatisfy({ $0 < 0.3 }),
              abs(path[path.count - 1] - first) >= 2 else {
            return nil
        }

        return NoteEvent(
            start: note.start,
            duration: note.duration,
            note: note.note,
            attack: note.attack,
            gestures: note.gestures.filter {
                if case .slide = $0.kind {
                    return false
                }

                return true
            } + [
                NoteGesture(
                    kind: .slide(
                        MidiNote(Int(piece.values[0].rounded()))
                    ),
                    start: note.duration,
                    duration: Double(piece.first) * hop - note.end
                ),
            ],
            curve: note.curve,
            strength: note.strength
        )
    }

    func event(
        _ piece: Piece,
        after previous: NoteEvent?,
        in track: PitchTrack
    ) -> NoteEvent {
        let hop = track.hop
        let values = piece.values
        let start = Double(piece.first) * hop
        let duration = Double(values.count) * hop
        let sorted = values.sorted()
        let low = sorted[min(2, values.count / 12)]
        let high = sorted[values.count - 1 - values.count / 12]
        let trend = smoothed(
            values,
            radius: max(1, Int(0.09 / hop))
        )
        let shake = vibrato(
            values,
            trend: trend,
            hop: hop
        )
        var gestures: [NoteGesture] = []
        var note = MidiNote(
            Int(low.rounded())
        )

        // A bent string stays on its fret until it is let down, whether it is
        // shaken or struck again.
        if let previous,
           previous.bend >= options.bend,
           start - previous.end < 0.03,
           let last = previous.curve.last,
           last - Double(previous.note.value) >= options.bend,
           abs(values[0] - last) < 0.4
            || (abs(values[0] - last) < 1.5
                    && track.frames[piece.first].rise < options.strike / 2),
           low > Double(previous.note.value) - 0.3,
           high - Double(previous.note.value) <= options.reach {
            note = previous.note
        }

        if high - low > options.reach {
            note = MidiNote(
                Int(values[min(2, values.count - 1)].rounded())
            )
            gestures.append(
                NoteGesture(
                    kind: .slide(
                        MidiNote(Int(values[values.count - 1].rounded()))
                    ),
                    start: 0,
                    duration: duration
                )
            )
        } else {
            gestures += bends(
                shake == nil
                    ? smoothed(values, radius: 1)
                    : trend,
                above: Double(note.value),
                hop: hop
            )
        }

        if let shake {
            gestures.append(shake)
        }

        let around = max(0, piece.first - 1)...min(track.frames.count - 1, piece.first + 4)
        let rise = track.frames[around].map(\.rise).max() ?? 0
        let joined = previous.map { start - $0.end < 0.03 } ?? false

        return NoteEvent(
            start: start,
            duration: duration,
            note: note,
            attack: joined && rise < 2.5 ? .legato : .picked,
            gestures: gestures.sorted { $0.start < $1.start },
            curve: values,
            strength: strength(
                of: piece,
                in: track
            )
        )
    }

    /// Finds the moves between resting heights, ignoring vibrato-sized ones.
    func bends(
        _ values: [Double],
        above base: Double,
        hop: Double
    ) -> [NoteGesture] {
        guard values.count >= 5 else {
            return []
        }

        let line = values.map { $0 - base }
        var gestures: [NoteGesture] = []
        var turns = [(index: 0, value: line[0])]
        var rising: Bool?

        // Turning points at least a bend apart.
        for (index, value) in line.enumerated() {
            let last = turns[turns.count - 1]

            switch rising {
            case nil:
                if abs(value - last.value) >= options.bend {
                    rising = value > last.value
                    turns.append((index, value))
                } else if abs(value) < abs(last.value) && index < 6 {
                    turns[0] = (index, value)
                }

            case true?:
                if value >= last.value {
                    turns[turns.count - 1] = (index, value)
                } else if last.value - value >= options.bend {
                    rising = false
                    turns.append((index, value))
                }

            case false?:
                if value <= last.value {
                    turns[turns.count - 1] = (index, value)
                } else if value - last.value >= options.bend {
                    rising = true
                    turns.append((index, value))
                }
            }
        }

        if turns[0].value >= options.bend {
            gestures.append(
                NoteGesture(
                    kind: .prebend(turns[0].value),
                    start: 0,
                    duration: 0
                )
            )
        }

        for (from, to) in zip(turns, turns.dropFirst()) {
            // Trim the plateau: the move starts once it leaves its height and
            // ends when nine tenths of the way.
            let travel = to.value - from.value
            let begin = (from.index...to.index).last {
                abs(line[$0] - from.value) <= abs(travel) * 0.1
            } ?? from.index
            let finish = (begin...to.index).first {
                abs(line[$0] - from.value) >= abs(travel) * 0.9
            } ?? to.index

            gestures.append(
                NoteGesture(
                    kind: travel > 0
                        ? .bend(to.value)
                        : .release(max(0, to.value)),
                    start: Double(begin) * hop,
                    duration: Double(finish - begin) * hop
                )
            )
        }

        return gestures
    }

    func vibrato(
        _ values: [Double],
        trend: [Double],
        hop: Double
    ) -> NoteGesture? {
        let residue = zip(values, trend).map { $0 - $1 }
        var crossings: [Int] = []
        var swings: [Double] = []
        var extreme = 0.0
        var above: Bool?

        for (index, value) in residue.enumerated() {
            extreme = abs(value) > abs(extreme) ? value : extreme

            guard abs(value) > 0.03 else {
                continue
            }

            if let side = above,
               side != (value > 0) {
                crossings.append(index)
                swings.append(abs(extreme))
                extreme = value
            }

            above = value > 0
        }

        // The longest stretch of evenly spaced swings.
        var best: Range<Int>?
        var begin = 0

        for index in 1..<max(1, crossings.count) {
            let gap = Double(crossings[index] - crossings[index - 1]) * hop

            if gap < 0.05 || gap > 0.19 || swings[index] < 0.08 {
                begin = index
            } else if index - begin >= 3,
                      index - begin > (best?.count ?? 0) {
                best = begin..<index
            }
        }

        guard let best else {
            return nil
        }

        let span = Double(crossings[best.upperBound] - crossings[best.lowerBound]) * hop
        let window = values[crossings[best.lowerBound]..<crossings[best.upperBound]]
        let local = trend[crossings[best.lowerBound]..<crossings[best.upperBound]]
        let spread = zip(window, local).map { $0 - $1 }.sorted()
        let depth = spread[spread.count - 1 - spread.count / 10] - spread[spread.count / 10]

        return NoteGesture(
            kind: .vibrato(
                rate: Double(best.count) / 2 / span,
                depth: depth * 100
            ),
            start: Double(crossings[best.lowerBound]) * hop,
            duration: span
        )
    }

    func smoothed(
        _ values: [Double],
        radius: Int
    ) -> [Double] {
        values.indices.map { index in
            // Shrink evenly at the edges so the ends are not pulled inward.
            let reach = min(
                radius,
                index,
                values.count - 1 - index
            )
            let slice = values[index - reach...index + reach]

            return slice.reduce(0, +) / Double(slice.count)
        }
    }
}
