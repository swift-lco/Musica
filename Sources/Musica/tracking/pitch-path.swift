import Foundation

/// The best continuous path through the scores; nil marks silence.
struct PitchPath {
    let indices: [Int?]

    init(
        scores: PitchSalience,
        options: PitchTrackingOptions
    ) {
        let width = scores.width
        let count = scores.count
        let silence = Float(options.silence)
        let leap = Float(options.leap)
        let gate: Float = 0.3
        // The fastest glide followed as one movement, in grid steps.
        let reach = max(
            1,
            Int(0.9 / options.resolution)
        )
        let glide = Float(0.12 * options.resolution)
        let quiet = Int32(-1)

        var totals = [Float](
            repeating: 0,
            count: width
        )
        var rest: Float = 0
        var origins = [Int32](
            repeating: quiet,
            count: width * count
        )
        var rests = [Int32](
            repeating: quiet,
            count: count
        )

        for frame in 0..<count {
            let leader = totals.indices.max {
                totals[$0] < totals[$1]
            } ?? 0
            let peak = totals[leader]
            var next = totals

            for index in 0..<width {
                var best = peak - leap
                var origin = Int32(leader)

                if rest - gate > best {
                    best = rest - gate
                    origin = quiet
                }

                for source in max(0, index - reach)...min(width - 1, index + reach) {
                    let value = totals[source] - glide * Float(abs(source - index))

                    if value > best {
                        best = value
                        origin = Int32(source)
                    }
                }

                next[index] = best + scores.score(
                    frame: frame,
                    index: index
                )
                origins[frame * width + index] = origin
            }

            if peak - gate > rest {
                rest = peak - gate
                rests[frame] = Int32(leader)
            }

            rest += silence

            // Keep the running totals near zero.
            let top = max(rest, next.max() ?? 0)

            rest -= top
            totals = next.map { $0 - top }
        }

        var current = quiet

        if let leader = totals.indices.max(by: { totals[$0] < totals[$1] }),
           totals[leader] > rest {
            current = Int32(leader)
        }

        var indices = [Int?](
            repeating: nil,
            count: count
        )

        for frame in stride(from: count - 1, through: 0, by: -1) {
            if current == quiet {
                current = rests[frame]
            } else {
                indices[frame] = Int(current)
                current = origins[frame * width + Int(current)]
            }
        }

        self.indices = indices
    }
}
