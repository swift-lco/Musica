import Foundation
import Musica
import TestFlows

extension MusicaFlowSuite {
    static var checkingFlow: Test {
        Test(
            "checking",
            tags: [
                "transcription",
                "checking",
            ]
        ) {
            Step("reads back what it plays") {
                let reading = try LineReader().read(
                    samples: rendered(melody),
                    sampleRate: rate
                )

                try Expect.equal(
                    reading.notes.map(\.note.value),
                    melody.map(\.note.value),
                    "round-trip.notes"
                )
                try Expect.true(
                    zip(reading.notes, melody).allSatisfy { $0.matches($1) },
                    "round-trip.starts"
                )
                try Expect.equal(
                    reading.notes.count(where: \.isDoubtful),
                    0,
                    "round-trip.sure"
                )
            }

            Step("hears that a note is wrong") {
                let evidence = try LineEvidence(
                    samples: rendered(melody),
                    sampleRate: rate
                )

                for shift in [-12, -1, 1, 12] {
                    var wrong = melody

                    wrong[2] = note(
                        wrong[2].start,
                        wrong[2].duration,
                        wrong[2].note.value + shift
                    )
                    try Expect.true(
                        score(wrong, evidence) < score(melody, evidence),
                        "evidence.shift-\(shift)"
                    )
                }

                var short = melody

                short.remove(at: 3)
                try Expect.true(
                    score(short, evidence) < score(melody, evidence),
                    "evidence.missing"
                )
            }

            Step("repairs a line from a better reading and then stops") {
                let evidence = try LineEvidence(
                    samples: rendered(melody),
                    sampleRate: rate
                )
                var wrong = melody

                wrong[1] = note(wrong[1].start, wrong[1].duration, 75)
                wrong.remove(at: 4)

                let result = LineRefiner().refine(
                    wrong,
                    readings: [melody, wrong],
                    evidence: evidence
                )

                try Expect.equal(
                    result.notes,
                    melody,
                    "refine.repaired"
                )
                try Expect.equal(
                    result.rounds,
                    1,
                    "refine.settles"
                )
            }
        }
    }
}

private let rate = 44_100

private let melody = [
    note(0.10, 0.30, 60),
    note(0.40, 0.25, 63),
    note(0.65, 0.35, 67),
    note(1.00, 0.20, 65),
    note(1.20, 0.40, 72),
    note(1.70, 0.40, 70),
]

private func note(
    _ start: Double,
    _ duration: Double,
    _ pitch: Int
) -> NoteEvent {
    NoteEvent(
        start: start,
        duration: duration,
        note: MidiNote(pitch),
        curve: Array(repeating: Double(pitch), count: 20)
    )
}

private func rendered(
    _ notes: [NoteEvent]
) -> [Float] {
    LineRenderer().render(
        notes,
        duration: 2.3,
        sampleRate: rate
    )
}

private func score(
    _ notes: [NoteEvent],
    _ evidence: LineEvidence
) -> Double {
    LineRefiner().score(
        notes,
        from: 0,
        to: 2.3,
        evidence: evidence
    )
}
