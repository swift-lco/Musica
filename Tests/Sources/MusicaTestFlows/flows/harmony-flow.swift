import Musica
import TestFlows

extension MusicaFlowSuite {
    static var harmonyFlow: Test {
        Test(
            "harmony",
            tags: [
                "key",
                "scale",
            ]
        ) {
            Step("finds C major in its scale") {
                try Expect.equal(
                    KeyEstimator().estimates(
                        PitchClassProfile(
                            melody: line([60, 62, 64, 65, 67, 69, 71, 72, 67, 64, 60])
                        )
                    ).first?.scale.name,
                    "C major",
                    "key.c-major"
                )
            }

            Step("lets the bass decide between scales with the same notes") {
                // C minor and G phrygian share every note.
                let melody = line([60, 62, 63, 65, 67, 68, 70])

                try Expect.equal(
                    KeyEstimator().estimates(
                        PitchClassProfile(
                            melody: melody,
                            bass: line([31, 36, 31, 36])
                        )
                    ).first?.scale.name,
                    "C minor",
                    "key.bass-resolution"
                )
            }

            Step("counts a bend at the pitch it reaches") {
                let profile = PitchClassProfile(
                    melody: [
                        NoteEvent(
                            start: 0,
                            duration: 1,
                            note: MidiNote(65),
                            gestures: [
                                NoteGesture(kind: .bend(1.9), start: 0, duration: 0.2),
                            ]
                        ),
                    ]
                )

                try Expect.equal(
                    profile.weights[PitchClass.g.semitone],
                    1,
                    "key.bend-target"
                )
            }

            Step("has no key without notes") {
                try Expect.equal(
                    KeyEstimator().estimates(PitchClassProfile()).count,
                    0,
                    "key.empty"
                )
            }
        }
    }
}

private func line(
    _ notes: [Int]
) -> [NoteEvent] {
    notes.enumerated().map { index, note in
        NoteEvent(
            start: Double(index) * 0.5,
            duration: 0.5,
            note: MidiNote(note)
        )
    }
}
