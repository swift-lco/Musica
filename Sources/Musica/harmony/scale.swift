import Foundation

public struct Scale: Sendable, Codable, Hashable {
    public enum Mode: String, Sendable, Codable, Hashable, CaseIterable {
        case major
        case minor
        case dorian
        case mixolydian
        case phrygian
        case lydian
        case harmonicMinor = "harmonic minor"

        public var steps: [Int] {
            switch self {
            case .major: return [0, 2, 4, 5, 7, 9, 11]
            case .minor: return [0, 2, 3, 5, 7, 8, 10]
            case .dorian: return [0, 2, 3, 5, 7, 9, 10]
            case .mixolydian: return [0, 2, 4, 5, 7, 9, 10]
            case .phrygian: return [0, 1, 3, 5, 7, 8, 10]
            case .lydian: return [0, 2, 4, 6, 7, 9, 11]
            case .harmonicMinor: return [0, 2, 3, 5, 7, 8, 11]
            }
        }

        public var isMinor: Bool {
            steps.contains(3)
        }

        /// Seldom the key of a piece; the same notes usually have another home.
        public var isRare: Bool {
            self == .phrygian || self == .lydian
        }

        /// The five notes most lead playing in the mode rests on.
        public var pentatonic: [Int] {
            isMinor
                ? [0, 3, 5, 7, 10]
                : [0, 2, 4, 7, 9]
        }
    }

    public let tonic: PitchClass
    public let mode: Mode

    public init(
        tonic: PitchClass,
        mode: Mode
    ) {
        self.tonic = tonic
        self.mode = mode
    }

    public var name: String {
        "\(tonic.name) \(mode.rawValue)"
    }

    public var notes: [PitchClass] {
        mode.steps.map {
            PitchClass(tonic.semitone + $0)
        }
    }

    public func contains(
        _ pitchClass: PitchClass
    ) -> Bool {
        notes.contains(pitchClass)
    }

    /// Semitones above the tonic.
    public func degree(
        of pitchClass: PitchClass
    ) -> Int {
        PitchClass(pitchClass.semitone - tonic.semitone).semitone
    }
}
