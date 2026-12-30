import Foundation

public struct FretPlacement: Sendable, Codable, Hashable {
    public struct Step: Sendable, Codable, Hashable {
        public let position: FretPosition
        /// The fret under the index finger.
        public let hand: Int

        public init(
            position: FretPosition,
            hand: Int
        ) {
            self.position = position
            self.hand = hand
        }
    }

    /// One per note; nil when the note is not on this fretboard.
    public let steps: [Step?]
    /// Total effort. Only comparable for the same notes.
    public let cost: Double

    public init(
        steps: [Step?],
        cost: Double
    ) {
        self.steps = steps
        self.cost = cost
    }
}

/// Finds the easiest way to finger a line: few hand shifts, notes under four
/// fingers, bends where a string can really be bent.
///
/// The recording does not say which string was used, so this is a proposal,
/// except where someone saw the hand: there it follows the sighting.
public struct FretPlacer: Sendable {
    public enum Preference: String, Sendable, Codable, Hashable, CaseIterable {
        case natural
        case low
        case high
    }

    public let fretboard: Fretboard
    public let preference: Preference
    public let sightings: [HandSighting]

    public init(
        fretboard: Fretboard,
        preference: Preference = .natural,
        sightings: [HandSighting] = []
    ) {
        self.fretboard = fretboard
        self.preference = preference
        self.sightings = sightings
    }

    public func place(
        _ notes: [NoteEvent]
    ) -> FretPlacement {
        var layers: [Layer] = []
        var steps = [FretPlacement.Step?](
            repeating: nil,
            count: notes.count
        )

        for (index, event) in notes.enumerated() {
            let choices = fretboard.positions(
                for: event.note
            ).flatMap { position in
                hands(for: position).map { hand in
                    Choice(
                        step: .init(
                            position: position,
                            hand: hand
                        ),
                        effort: effort(
                            of: position,
                            hand: hand,
                            event: event
                        )
                    )
                }
            }

            guard !choices.isEmpty else {
                continue
            }

            guard let previous = layers.last else {
                layers.append(
                    Layer(
                        index: index,
                        choices: choices,
                        totals: choices.map(\.effort),
                        origins: choices.map { _ in 0 }
                    )
                )
                continue
            }

            let before = notes[previous.index]
            var totals: [Double] = []
            var origins: [Int] = []

            for choice in choices {
                var best = Double.infinity
                var origin = 0

                for (source, candidate) in previous.choices.enumerated() {
                    let total = previous.totals[source] + move(
                        from: candidate.step,
                        after: before,
                        to: choice.step,
                        for: event
                    )

                    if total < best {
                        best = total
                        origin = source
                    }
                }

                totals.append(best + choice.effort)
                origins.append(origin)
            }

            layers.append(
                Layer(
                    index: index,
                    choices: choices,
                    totals: totals,
                    origins: origins
                )
            )
        }

        guard let last = layers.last,
              var current = last.totals.indices.min(by: { last.totals[$0] < last.totals[$1] }) else {
            return FretPlacement(
                steps: steps,
                cost: 0
            )
        }

        let cost = last.totals[current]

        for layer in layers.reversed() {
            steps[layer.index] = layer.choices[current].step
            current = layer.origins[current]
        }

        return FretPlacement(
            steps: steps,
            cost: cost
        )
    }
}

private extension FretPlacer {
    struct Choice {
        let step: FretPlacement.Step
        let effort: Double
    }

    struct Layer {
        let index: Int
        let choices: [Choice]
        let totals: [Double]
        let origins: [Int]
    }

    /// Hand positions that reach the fret: four fingers and one stretch.
    func hands(
        for position: FretPosition
    ) -> [Int] {
        guard position.fret > 0 else {
            return Array(1...12)
        }

        return Array(
            max(1, position.fret - 4)...position.fret
        )
    }

    func effort(
        of position: FretPosition,
        hand: Int,
        event: NoteEvent
    ) -> Double {
        let finger = position.fret - hand
        let above = fretboard.strings.count - 1 - position.string
        var effort = finger == 4 ? 0.8 : 0

        if position.fret == 0 {
            effort += 0.6
        }

        if position.fret > 17 {
            effort += Double(position.fret - 17) * 0.08
        }

        let bend = max(
            event.bend,
            0
        )

        if bend >= 0.7 {
            // Bends want an unwound string and fingers behind the bending one.
            effort += position.fret == 0 ? 50 : 0
            effort += above >= 3 ? 2.5 * bend : 0
            effort += finger == 0 ? 0.5 * bend : 0
            effort += position.fret < 5 ? 0.35 * Double(5 - position.fret) * bend : 0
        }

        if case .vibrato? = event.gestures.first(where: {
            if case .vibrato = $0.kind {
                return true
            }

            return false
        })?.kind {
            effort += position.fret == 0 ? 20 : 0
            effort += finger == 4 ? 0.5 : 0
        }

        if let destination = event.destination {
            let fret = position.fret + destination.value - event.note.value

            effort += (1...fretboard.frets).contains(fret) ? 0 : 6
        }

        if let sighting = sightings.first(where: { $0.covers(event) }) {
            let away = max(
                0,
                sighting.lowest - hand,
                hand - sighting.highest
            )

            effort += Double(away) * 1.5
            // A seen hand rests over four frets; the stretch is a last resort.
            effort += finger == 4 ? 0.8 : 0
        }

        switch preference {
        case .natural:
            break

        case .low:
            effort += Double(hand) * 0.12

        case .high:
            effort += Double(max(0, 15 - hand)) * 0.12
        }

        return effort
    }

    func move(
        from: FretPlacement.Step,
        after before: NoteEvent,
        to: FretPlacement.Step,
        for event: NoteEvent
    ) -> Double {
        let slid = (before.destination?.value ?? before.note.value) - before.note.value
        let hand = from.hand + slid
        let shift = Double(abs(to.hand - hand))
        let gap = max(
            0.05,
            event.start - before.end + min(before.duration, 0.3) * 0.5
        )
        // A pause makes a shift cheap, a fast run makes it dear.
        let haste = min(
            1.6,
            0.25 + 0.12 / gap
        )
        let strings = abs(to.position.string - from.position.string)
        var cost = shift > 0
            ? (0.5 + shift * 0.35) * haste
            : 0

        cost += Double(max(0, strings - 1)) * 0.35
        cost += strings == 1 ? 0.08 : 0

        if event.attack == .legato,
           strings > 0 {
            // Hammer-ons and pull-offs stay on their string.
            cost += 1.2
        }

        return cost
    }
}
