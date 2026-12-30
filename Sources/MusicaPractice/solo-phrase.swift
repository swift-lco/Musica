import Musica

/// Notes played without a rest: what to learn, and to loop, at a time.
public struct SoloPhrase: Sendable, Codable {
    public let start: Double
    public let end: Double
    /// Positions in the transcription's notes.
    public let first: Int
    public let last: Int

    public var notes: ClosedRange<Int> {
        first...last
    }

    /// A phrase ends where the line rests, sooner once it has become long.
    public static func phrases(
        of notes: [NoteEvent]
    ) -> [SoloPhrase] {
        var phrases: [SoloPhrase] = []

        for (index, note) in notes.enumerated() {
            if let phrase = phrases.last {
                let rest = note.start - phrase.end
                let isLong = phrase.end - phrase.start > 6

                if rest <= 0.1 || (rest <= 0.3 && !isLong) {
                    phrases[phrases.count - 1] = SoloPhrase(
                        start: phrase.start,
                        end: note.start + note.duration,
                        first: phrase.first,
                        last: index
                    )
                    continue
                }
            }

            phrases.append(
                SoloPhrase(
                    start: note.start,
                    end: note.start + note.duration,
                    first: index,
                    last: index
                )
            )
        }

        return phrases
    }
}
