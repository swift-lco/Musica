import Foundation

/// Transcribes a line, checks the result against the recording, repairs what
/// another reading explains better, and says how sure each note is.
public struct LineReader: Sendable {
    public struct Reading: Sendable {
        public let notes: [NoteEvent]
        /// Notes several readings hear that are not among `notes`.
        public let candidates: [NoteEvent]
        public let changes: [LineRefiner.Change]
        public let duration: Double
    }

    public let tracking: PitchTrackingOptions
    public let refiner: LineRefiner

    public init(
        tracking: PitchTrackingOptions = .guitar,
        refiner: LineRefiner = .init()
    ) {
        self.tracking = tracking
        self.refiner = refiner
    }

    public func read(
        samples: [Float],
        sampleRate: Int
    ) throws -> Reading {
        let track = try PitchTracker(
            options: tracking
        ).track(
            samples: samples,
            sampleRate: sampleRate
        )
        let first = NoteTranscriber().transcribe(track)

        guard !first.isEmpty else {
            return Reading(
                notes: [],
                candidates: [],
                changes: [],
                duration: track.duration
            )
        }

        let readings = try NoteTranscriber.readings(
            samples: samples,
            sampleRate: sampleRate,
            tracking: tracking
        )
        let refined = refiner.refine(
            first,
            readings: readings,
            evidence: try LineEvidence(
                samples: samples,
                sampleRate: sampleRate,
                standard: tracking.standard
            )
        )

        let notes = refined.notes.map { $0.heard(by: $0.agreement(among: readings)) }
        var candidates: [NoteEvent] = []

        for note in readings.joined()
        where note.duration >= 0.045
            && !notes.contains(where: { $0.matches(note) })
            && !candidates.contains(where: { $0.matches(note) }) {
            let share = note.agreement(among: readings)

            if share >= 0.6 {
                candidates.append(note.heard(by: share))
            }
        }

        return Reading(
            notes: notes,
            candidates: candidates.sorted { $0.start < $1.start },
            changes: refined.changes,
            duration: track.duration
        )
    }
}
