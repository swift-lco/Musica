import Foundation

/// A place on the neck. `string` counts up from the lowest string at 0.
public struct FretPosition: Sendable, Codable, Hashable {
    public let string: Int
    public let fret: Int

    public init(
        string: Int,
        fret: Int
    ) {
        self.string = string
        self.fret = fret
    }
}

public struct Fretboard: Sendable, Hashable {
    public let name: String
    /// Open strings from low to high.
    public let strings: [MidiNote]
    public let frets: Int

    public init(
        name: String,
        strings: [MidiNote],
        frets: Int = 22
    ) throws {
        guard !strings.isEmpty,
              frets > 0 else {
            throw MusicaError.invalidTuning(
                name
            )
        }

        self.name = name
        self.strings = strings
        self.frets = frets
    }

    public init(
        tuning: Tuning,
        frets: Int = 22
    ) throws {
        try self.init(
            name: tuning.name,
            strings: tuning.targets.map(\.note),
            frets: frets
        )
    }

    public func positions(
        for note: MidiNote
    ) -> [FretPosition] {
        strings.indices.compactMap { string in
            let fret = note.value - strings[string].value

            return (0...frets).contains(fret)
                ? FretPosition(string: string, fret: fret)
                : nil
        }
    }

    public func note(
        at position: FretPosition
    ) -> MidiNote {
        MidiNote(
            strings[position.string].value + position.fret
        )
    }
}

public extension GuitarTuning {
    /// The tunings worth trying on a recording, by name.
    static let names = [
        "standard",
        "eb",
        "d",
        "drop-d",
    ]

    static func named(
        _ name: String,
        pitch: PitchStandard = .standard
    ) throws -> Tuning {
        let base = standard(
            pitch: pitch
        ).targets.map(\.note.value)
        let notes: [Int]

        switch name.lowercased() {
        case "standard":
            notes = base

        case "eb":
            notes = base.map { $0 - 1 }

        case "d":
            notes = base.map { $0 - 2 }

        case "drop-d":
            notes = [base[0] - 2] + base.dropFirst()

        default:
            throw MusicaError.invalidTuning(
                name
            )
        }

        return Tuning(
            name: name.lowercased(),
            targets: notes.map { value in
                let note = MidiNote(value)

                return TuningTarget(
                    name: note.name,
                    note: note,
                    frequency: PitchMath.frequency(
                        for: note,
                        standard: pitch
                    )
                )
            }
        )
    }
}
