import Foundation

/// Plays notes back as sound, bends and vibrato included, so that what was
/// written down can be held against what was recorded.
public struct LineRenderer: Sendable {
    /// Loudness of each harmonic, the fundamental first.
    public var partials: [Double]
    /// Loudness of the line; 1 is full scale.
    public var level: Double
    /// Seconds in which a held note falls to a third.
    public var decay: Double

    public init(
        partials: [Double] = [1, 0.7, 0.5, 0.35, 0.25, 0.15, 0.1, 0.08],
        level: Double = 0.2,
        decay: Double = 1.6
    ) {
        self.partials = partials
        self.level = level
        self.decay = decay
    }

    public func render(
        _ notes: [NoteEvent],
        duration: Double,
        sampleRate: Int
    ) -> [Float] {
        let count = Int(duration * Double(sampleRate))
        let whole = max(1e-9, partials.reduce(0, +))
        var output = [Float](
            repeating: 0,
            count: max(0, count)
        )
        var phase = 0.0

        for note in notes {
            let start = Int(note.start * Double(sampleRate))
            let length = Int(note.duration * Double(sampleRate))
            // A picked string starts fresh and bright; a hammered one runs on.
            let isPicked = note.attack == .picked
            let attack = isPicked ? 0.003 : 0.008

            for offset in 0..<max(0, length) where start + offset < count {
                let time = Double(offset) / Double(sampleRate)
                let frequency = PitchMath.frequency(
                    forPitch: pitch(of: note, at: time)
                )

                phase += frequency / Double(sampleRate)

                var tone = 0.0

                for (index, partial) in partials.enumerated()
                where frequency * Double(index + 1) < Double(sampleRate) * 0.45 {
                    tone += partial * sin(2 * .pi * Double(index + 1) * phase)
                }

                let edge = min(
                    1,
                    time / attack,
                    (note.duration - time) / 0.006
                )
                let strike = isPicked
                    ? 1 + 0.9 * exp(-time / 0.025)
                    : 1
                let envelope = max(0, edge) * strike * exp(-time / decay)

                output[start + offset] += Float(
                    level * tone / whole * envelope
                )
            }
        }

        return output
    }

    /// The curve holds one pitch per frame, each at the middle of its share.
    private func pitch(
        of note: NoteEvent,
        at time: Double
    ) -> Double {
        guard let last = note.curve.last,
              note.duration > 0 else {
            return Double(note.note.value)
        }

        let position = time / note.duration * Double(note.curve.count) - 0.5
        let index = Int(position.rounded(.down))

        guard index >= 0 else {
            return note.curve[0]
        }

        guard index + 1 < note.curve.count else {
            return last
        }

        let share = position - Double(index)

        return note.curve[index] * (1 - share) + note.curve[index + 1] * share
    }
}
