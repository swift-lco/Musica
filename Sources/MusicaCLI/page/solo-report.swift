import Foundation
import Musica

struct SoloReport: Sendable, Codable {
    struct Audio: Sendable, Codable {
        let name: String
        let path: String

        init(
            _ pair: String
        ) throws {
            let parts = pair.split(
                separator: "=",
                maxSplits: 1
            )

            guard parts.count == 2 else {
                throw SoloError.invalid_audio(pair)
            }

            self.name = String(parts[0])
            self.path = String(parts[1])
        }
    }

    struct Fingering: Sendable, Codable {
        let tuning: String
        let preference: FretPlacer.Preference
        let strings: [MidiNote]
        let frets: Int
        let placement: FretPlacement
        /// Notes this tuning cannot reach.
        let missing: Int
    }

    let title: String
    let origin: Double
    let audioOffset: Double
    let audio: [Audio]
    let duration: Double
    let notes: [NoteEvent]
    let bass: [NoteEvent]
    let keys: [KeyEstimate]
    let sections: [KeySection]
    /// Median distance of steady notes from the reference pitch, in cents.
    let detune: Double
    let fingerings: [Fingering]

    init(
        title: String,
        origin: Double,
        audioOffset: Double,
        audio: [Audio],
        duration: Double,
        notes: [NoteEvent],
        bass: [NoteEvent]
    ) throws {
        let estimator = KeyEstimator()

        self.title = title
        self.origin = origin
        self.audioOffset = audioOffset
        self.audio = audio
        self.duration = duration
        self.notes = notes
        self.bass = bass
        self.keys = Array(
            estimator.estimates(
                PitchClassProfile(
                    melody: notes,
                    bass: bass
                )
            ).prefix(5)
        )
        self.sections = estimator.sections(
            melody: notes,
            bass: bass
        )

        let offsets = notes.filter {
            $0.gestures.isEmpty && $0.duration > 0.08
        }.map { note in
            note.curve.sorted()[note.curve.count / 2] - Double(note.note.value)
        }.sorted()

        self.detune = offsets.isEmpty ? 0 : offsets[offsets.count / 2] * 100
        self.fingerings = try GuitarTuning.names.flatMap { name in
            let board = try Fretboard(
                tuning: GuitarTuning.named(name)
            )

            return FretPlacer.Preference.allCases.map { preference in
                let placement = FretPlacer(
                    fretboard: board,
                    preference: preference
                ).place(notes)

                return Fingering(
                    tuning: name,
                    preference: preference,
                    strings: board.strings,
                    frets: board.frets,
                    placement: placement,
                    missing: placement.steps.count { $0 == nil }
                )
            }
        }
    }
}
