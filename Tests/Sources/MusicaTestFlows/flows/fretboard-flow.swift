import Musica
import TestFlows

extension MusicaFlowSuite {
    static var fretboardFlow: Test {
        Test(
            "fretboard",
            tags: [
                "fretboard",
                "tab",
            ]
        ) {
            Step("lists every place for a note") {
                let board = try standard()

                try Expect.equal(
                    board.positions(for: MidiNote(64)).map(\.fret),
                    [19, 14, 9, 5, 0],
                    "positions.e4"
                )
            }

            Step("places every note at its own pitch") {
                let board = try standard()
                let notes = line([60, 63, 65, 67, 70, 72, 75])
                let steps = FretPlacer(fretboard: board).place(notes).steps

                for (note, step) in zip(notes, steps) {
                    let step = try Expect.notNil(step, "placement.present")

                    try Expect.equal(
                        board.note(at: step.position),
                        note.note,
                        "placement.pitch"
                    )
                }
            }

            Step("keeps a pentatonic run under one hand") {
                let steps = FretPlacer(
                    fretboard: try standard()
                ).place(
                    line([60, 63, 65, 67, 70, 72, 75])
                ).steps.compactMap { $0 }

                try Expect.equal(
                    Set(steps.map(\.hand)).count,
                    1,
                    "placement.one-position"
                )
            }

            Step("bends an unwound, fretted string") {
                let step = try Expect.notNil(
                    FretPlacer(
                        fretboard: try standard()
                    ).place([
                        NoteEvent(
                            start: 0,
                            duration: 1,
                            note: MidiNote(64),
                            gestures: [
                                NoteGesture(kind: .bend(2), start: 0, duration: 0.2),
                            ]
                        ),
                    ]).steps[0],
                    "bend.placed"
                )

                try Expect.true(
                    step.position.string >= 3 && step.position.fret > 0,
                    "bend.string"
                )
            }

            Step("leaves out what the tuning cannot reach") {
                try Expect.isNil(
                    FretPlacer(
                        fretboard: try standard()
                    ).place(
                        line([39])
                    ).steps[0],
                    "placement.unreachable"
                )
                try Expect.notNil(
                    FretPlacer(
                        fretboard: try Fretboard(tuning: GuitarTuning.named("eb"))
                    ).place(
                        line([39])
                    ).steps[0],
                    "placement.eb"
                )
            }
        }
    }
}

private func standard() throws -> Fretboard {
    try Fretboard(
        tuning: GuitarTuning.named("standard")
    )
}

private func line(
    _ notes: [Int]
) -> [NoteEvent] {
    notes.enumerated().map { index, note in
        NoteEvent(
            start: Double(index) * 0.2,
            duration: 0.2,
            note: MidiNote(note)
        )
    }
}
