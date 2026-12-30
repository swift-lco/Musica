import Foundation

/// The pitch of one melodic line over time, in fractional MIDI notes.
public struct PitchTrack: Sendable, Codable, Hashable {
    public struct Frame: Sendable, Codable, Hashable {
        /// Nil where no pitched sound leads.
        public let pitch: Double?
        /// Harmonic evidence for the pitch, about 1 for a clear loud note.
        public let strength: Double
        /// Rise in level against the previous frames, in decibels.
        public let rise: Double

        public init(
            pitch: Double?,
            strength: Double,
            rise: Double = 0
        ) {
            self.pitch = pitch
            self.strength = strength
            self.rise = rise
        }
    }

    public let hop: Double
    public let frames: [Frame]

    public init(
        hop: Double,
        frames: [Frame]
    ) {
        self.hop = hop
        self.frames = frames
    }

    public var duration: Double {
        Double(frames.count) * hop
    }
}
