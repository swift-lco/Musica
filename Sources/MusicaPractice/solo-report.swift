import Foundation
import Musica

/// A transcription with what follows from it: phrases, key, fingerings.
public struct SoloReport: Sendable, Codable {
    /// A recording the page can play. A relative path is relative to it.
    public struct Audio: Sendable, Codable {
        public let name: String
        public let path: String

        public init(
            name: String,
            path: String
        ) {
            self.name = name
            self.path = path
        }
    }

    public struct Fingering: Sendable, Codable {
        public let tuning: String
        public let preference: FretPlacer.Preference
        public let strings: [MidiNote]
        public let frets: Int
        public let placement: FretPlacement
        /// Notes this tuning cannot reach.
        public let missing: Int
    }

    public let title: String
    public let origin: Double
    public let audioOffset: Double
    public let audio: [Audio]
    public let duration: Double
    public let notes: [NoteEvent]
    public let bass: [NoteEvent]
    public let candidates: [NoteEvent]
    public let sightings: [HandSighting]
    public let phrases: [SoloPhrase]
    public let keys: [KeyEstimate]
    public let sections: [KeySection]
    /// Median distance of steady notes from the reference pitch, in cents.
    public let detune: Double
    public let fingerings: [Fingering]

    public init(
        _ transcription: SoloTranscription,
        audio: [Audio] = [],
        audioOffset: Double = 0
    ) throws {
        let estimator = KeyEstimator()

        let notes = transcription.notes
        let bass = transcription.bass

        self.title = transcription.title
        self.origin = transcription.origin
        self.audioOffset = audioOffset
        self.audio = audio
        self.duration = transcription.duration
        self.notes = notes
        self.bass = bass
        self.candidates = transcription.candidates
        self.sightings = transcription.sightings
        self.phrases = SoloPhrase.phrases(of: notes)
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
                    preference: preference,
                    // The other preferences are for playing it elsewhere.
                    sightings: preference == .natural
                        ? transcription.sightings
                        : []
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

    /// Whether the hand was seen while the note sounded.
    public func isSeen(
        _ note: NoteEvent
    ) -> Bool {
        sightings.contains { $0.covers(note) }
    }
}
