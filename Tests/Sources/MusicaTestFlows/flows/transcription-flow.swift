import Foundation
import Musica
import TestFlows

extension MusicaFlowSuite {
    static var transcriptionFlow: Test {
        Test(
            "transcription",
            tags: [
                "tracking",
                "transcription",
            ]
        ) {
            Step("follows fretted notes in order") {
                let notes = try transcribed([
                    .init(0.4) { _ in 60 },
                    .init(0.3) { _ in 63 },
                    .init(0.3) { _ in 65 },
                    .init(0.4) { _ in 72 },
                ])

                try Expect.equal(
                    notes.map(\.note.value),
                    [60, 63, 65, 72],
                    "transcription.notes"
                )
                try Expect.approximatelyEqual(
                    notes[1].start,
                    0.4,
                    tolerance: 0.04,
                    "transcription.onset"
                )
            }

            Step("reads a slow bend as one fretted note") {
                let notes = try transcribed([
                    .init(1.2) { time in
                        65 + 2 * min(1, max(0, (time - 0.2) / 0.4))
                    },
                ])

                try Expect.equal(
                    notes.map(\.note.value),
                    [65],
                    "bend.fretted"
                )
                try Expect.approximatelyEqual(
                    notes[0].bend,
                    2,
                    tolerance: 0.15,
                    "bend.amount"
                )
                try Expect.equal(
                    notes[0].target.value,
                    67,
                    "bend.target"
                )
            }

            Step("reads a bend let down again") {
                let notes = try transcribed([
                    .init(1.4) { time in
                        time < 0.7
                            ? 65 + 2 * min(1, max(0, (time - 0.15) / 0.25))
                            : 67 - 2 * min(1, max(0, (time - 0.9) / 0.25))
                    },
                ])

                try Expect.equal(
                    notes.count,
                    1,
                    "release.one-note"
                )
                try Expect.equal(
                    notes[0].gestures.map(kind),
                    ["bend", "release"],
                    "release.gestures"
                )
            }

            Step("measures vibrato and keeps the note whole") {
                let notes = try transcribed([
                    .init(1.5) { time in
                        69 + 0.35 * sin(2 * .pi * 5.5 * time)
                    },
                ])
                let gesture = try Expect.notNil(
                    notes[0].gestures.first,
                    "vibrato.found"
                )

                try Expect.equal(
                    notes.count,
                    1,
                    "vibrato.one-note"
                )

                guard case .vibrato(let rate, let depth) = gesture.kind else {
                    try Expect.true(false, "vibrato.kind")
                    return
                }

                try Expect.approximatelyEqual(
                    rate,
                    5.5,
                    tolerance: 0.4,
                    "vibrato.rate"
                )
                // The analysis window blunts the crests somewhat.
                try Expect.approximatelyEqual(
                    depth,
                    62,
                    tolerance: 16,
                    "vibrato.depth"
                )
            }

            Step("keeps the octave when the fundamental is weak") {
                let notes = try transcribed(
                    [.init(0.6) { _ in 72 }],
                    partials: [0.15, 1, 0.7, 0.5, 0.3, 0.2]
                )

                try Expect.equal(
                    notes.map(\.note.value),
                    [72],
                    "octave.weak-fundamental"
                )
            }

            Step("does not turn fast alternating notes into vibrato") {
                let notes = try transcribed(
                    (0..<6).map { index in
                        .init(0.12) { _ in index.isMultiple(of: 2) ? 65 : 63 }
                    }
                )

                try Expect.equal(
                    notes.map(\.note.value),
                    [65, 63, 65, 63, 65, 63],
                    "alternation.notes"
                )
            }

            Step("hears nothing in silence") {
                let track = try PitchTracker().track(
                    samples: Array(repeating: 0, count: 48_000),
                    sampleRate: 48_000
                )

                try Expect.equal(
                    NoteTranscriber().transcribe(track).count,
                    0,
                    "silence.notes"
                )
            }

            Step("reaches the low C of a five-string bass") {
                let track = try PitchTracker(
                    options: .bass
                ).track(
                    samples: Line(
                        notes: [.init(1) { _ in 24 }]
                    ).samples,
                    sampleRate: Line.sampleRate
                )

                try Expect.equal(
                    NoteTranscriber().transcribe(track).map(\.note.value),
                    [24],
                    "bass.low-c"
                )
            }
        }
    }
}

private func transcribed(
    _ notes: [Line.Note],
    partials: [Double] = Line.plucked
) throws -> [NoteEvent] {
    NoteTranscriber().transcribe(
        try PitchTracker().track(
            samples: Line(
                notes: notes,
                partials: partials
            ).samples,
            sampleRate: Line.sampleRate
        )
    )
}

private func kind(
    _ gesture: NoteGesture
) -> String {
    switch gesture.kind {
    case .bend: return "bend"
    case .prebend: return "prebend"
    case .release: return "release"
    case .vibrato: return "vibrato"
    case .slide: return "slide"
    }
}

/// A synthetic string: harmonics that follow a pitch curve, with a short decay
/// at each start and a little noise.
private struct Line {
    struct Note {
        let duration: Double
        let pitch: (Double) -> Double

        init(
            _ duration: Double,
            pitch: @escaping (Double) -> Double
        ) {
            self.duration = duration
            self.pitch = pitch
        }
    }

    static let sampleRate = 44_100
    static let plucked = [1, 0.7, 0.5, 0.35, 0.25, 0.15, 0.1, 0.08]

    let notes: [Note]
    var partials = plucked

    var samples: [Float] {
        var output: [Float] = []
        var generator = SystemRandomNumberGenerator()

        for note in notes {
            let count = Int(note.duration * Double(Self.sampleRate))
            var phase = 0.0

            for index in 0..<count {
                let time = Double(index) / Double(Self.sampleRate)

                phase += 2 * .pi * PitchMath.frequency(
                    forPitch: note.pitch(time)
                ) / Double(Self.sampleRate)

                let tone = partials.enumerated().reduce(0) {
                    $0 + $1.element * sin(Double($1.offset + 1) * phase)
                }
                let edge = min(
                    1,
                    time / 0.004,
                    (note.duration - time) / 0.004
                )
                let envelope = edge * (0.6 + 0.4 * exp(-time * 12))

                output.append(
                    Float(
                        0.12 * tone * envelope
                            + Double.random(in: -0.0005...0.0005, using: &generator)
                    )
                )
            }
        }

        return output
    }
}
