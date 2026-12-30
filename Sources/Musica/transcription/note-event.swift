import Foundation

/// One played note: what the fretting hand holds and what the string then does.
public struct NoteEvent: Sendable, Codable, Hashable {
    public enum Attack: String, Sendable, Codable, Hashable {
        case picked
        /// No new attack was heard: a hammer-on, pull-off or slide.
        case legato
    }

    public let start: Double
    public let duration: Double
    /// The fretted note. A bend only raises a string, so this is the lowest
    /// pitch the note rests on.
    public let note: MidiNote
    public let attack: Attack
    public let gestures: [NoteGesture]
    /// Pitch per frame, in fractional MIDI notes.
    public let curve: [Double]
    /// Mean harmonic evidence, about 1 for a clear loud note.
    public let strength: Double

    public init(
        start: Double,
        duration: Double,
        note: MidiNote,
        attack: Attack = .picked,
        gestures: [NoteGesture] = [],
        curve: [Double] = [],
        strength: Double = 1
    ) {
        self.start = start
        self.duration = duration
        self.note = note
        self.attack = attack
        self.gestures = gestures
        self.curve = curve
        self.strength = strength
    }

    public var end: Double {
        start + duration
    }

    /// Semitones the string is pushed at the note's highest bend.
    public var bend: Double {
        gestures.reduce(0) { highest, gesture in
            switch gesture.kind {
            case .bend(let amount), .prebend(let amount):
                return max(highest, amount)

            case .release, .vibrato, .slide:
                return highest
            }
        }
    }

    /// The pitch that is heard once a bend has arrived.
    public var target: MidiNote {
        MidiNote(
            note.value + Int(bend.rounded())
        )
    }

    /// Where a slide out of the note ends.
    public var destination: MidiNote? {
        gestures.lazy.compactMap { gesture in
            if case .slide(let note) = gesture.kind {
                return note
            }

            return nil
        }.first
    }
}

public struct NoteGesture: Sendable, Codable, Hashable {
    public enum Kind: Sendable, Codable, Hashable {
        /// Pushed up to this many semitones above the fretted note.
        case bend(Double)
        /// Already bent this far when struck.
        case prebend(Double)
        /// Let down to this many semitones above the fretted note.
        case release(Double)
        /// `rate` in hertz, `depth` in cents from trough to crest.
        case vibrato(rate: Double, depth: Double)
        case slide(MidiNote)
    }

    public let kind: Kind
    /// Seconds from the start of the note.
    public let start: Double
    public let duration: Double

    public init(
        kind: Kind,
        start: Double,
        duration: Double
    ) {
        self.kind = kind
        self.start = start
        self.duration = duration
    }
}
