import Foundation

public struct PitchTrackingOptions: Sendable, Hashable {
    /// Lowest and highest pitch that can be tracked.
    public var lowest: MidiNote
    public var highest: MidiNote
    /// Grid spacing in semitones. The result is refined below it.
    public var resolution: Double
    public var harmonics: Int
    /// Evidence a silent frame scores; higher drops more doubtful sound.
    public var silence: Double
    /// Cost of leaping to an unrelated pitch between two frames.
    public var leap: Double
    public var window: Double
    public var standard: PitchStandard

    public init(
        lowest: MidiNote,
        highest: MidiNote,
        resolution: Double = 0.1,
        harmonics: Int = 10,
        silence: Double = 0.42,
        leap: Double = 0.8,
        window: Double = 0.07,
        standard: PitchStandard = .standard
    ) {
        self.lowest = lowest
        self.highest = highest
        self.resolution = resolution
        self.harmonics = harmonics
        self.silence = silence
        self.leap = leap
        self.window = window
        self.standard = standard
    }

    /// A lead guitar in standard tuning with up to 24 frets.
    public static let guitar = PitchTrackingOptions(
        lowest: MidiNote(40),
        highest: MidiNote(90)
    )

    /// Reaches the low B of a five-string bass.
    public static let bass = PitchTrackingOptions(
        lowest: MidiNote(23),
        highest: MidiNote(58),
        window: 0.12
    )
}
