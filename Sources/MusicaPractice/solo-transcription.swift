import Musica

/// A lead line and its bass as notes in time: what a practice page is made
/// from, and all that has to be kept of a recording.
public struct SoloTranscription: Sendable, Codable {
    public let title: String
    /// Time in the original recording at which the solo starts.
    public let origin: Double
    public let duration: Double
    public let notes: [NoteEvent]
    public let bass: [NoteEvent]
    /// Notes that may be missing: heard in several readings, but not in most.
    public let candidates: [NoteEvent]
    /// Where the hand was seen while the solo was played.
    public let sightings: [HandSighting]

    public init(
        title: String,
        origin: Double,
        duration: Double,
        notes: [NoteEvent],
        bass: [NoteEvent],
        candidates: [NoteEvent] = [],
        sightings: [HandSighting] = []
    ) {
        self.title = title
        self.origin = origin
        self.duration = duration
        self.notes = notes
        self.bass = bass
        self.candidates = candidates
        self.sightings = sightings
    }
}
