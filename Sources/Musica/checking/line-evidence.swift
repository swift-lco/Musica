import Foundation

/// What a recording says about notes someone claims are in it.
///
/// It looks through a shorter window than the tracker does, so it is a second
/// look and not the first one repeated.
public struct LineEvidence: Sendable {
    public struct Stroke: Sendable, Hashable {
        public let time: Double
        /// How far the change stands out from what is around it.
        public let strength: Double
    }

    /// Moments at which something new sounds.
    public let strokes: [Stroke]
    public let duration: Double

    private let spectrogram: Spectrogram
    private let levels: [Double]
    private let totals: [Double]
    private let sums: [Double]
    private let floor: Int
    private let standard: PitchStandard

    public init(
        samples: [Float],
        sampleRate: Int,
        standard: PitchStandard = .standard
    ) throws {
        let spectrogram = try Spectrogram(
            samples: samples,
            sampleRate: sampleRate,
            window: 0.046,
            step: 0.0058,
            ceiling: 6_000
        )
        let bins = spectrogram.bins
        let floor = max(
            1,
            Int(spectrogram.bin(for: 75))
        )
        // Running sums, so that any band is read in two steps.
        var sums = [Double](
            repeating: 0,
            count: spectrogram.count * (bins + 1)
        )

        for frame in 0..<spectrogram.count {
            var sum = 0.0

            for bin in 0..<bins {
                if bin >= floor {
                    sum += Double(spectrogram.magnitude(frame: frame, bin: bin))
                }

                sums[frame * (bins + 1) + bin + 1] = sum
            }
        }

        let totals = (0..<spectrogram.count).map {
            sums[$0 * (bins + 1) + bins]
        }
        let loud = max(
            totals.sorted()[max(0, totals.count * 9 / 10 - 1)],
            1e-9
        )

        self.spectrogram = spectrogram
        self.sums = sums
        self.totals = totals
        self.floor = floor
        self.standard = standard
        self.duration = Double(samples.count) / Double(sampleRate)
        // Quiet sound says less than loud sound, but not nothing.
        self.levels = totals.map {
            min(1, ($0 / loud).squareRoot())
        }
        self.strokes = try Self.strokes(
            samples: samples,
            sampleRate: sampleRate
        )
    }

    public var hop: Double {
        spectrogram.hopSeconds
    }

    public var count: Int {
        spectrogram.count
    }

    public func frame(
        at time: Double
    ) -> Int {
        min(
            max(0, count - 1),
            max(0, Int((time / hop).rounded()))
        )
    }

    /// Loudness of a frame against the recording's loud parts, 0 to 1.
    public func level(
        frame: Int
    ) -> Double {
        levels[frame]
    }

    /// Share of a frame's sound that lies on the harmonics of `pitch`, beyond
    /// what they would cover by chance. An octave too low scores no better
    /// than chance: its extra harmonics are missing.
    public func fit(
        pitch: Double,
        frame: Int
    ) -> Double {
        let total = totals[frame]

        guard total > 1e-9 else {
            return 0
        }

        let fundamental = PitchMath.frequency(
            forPitch: pitch,
            standard: standard
        )
        let reach = min(
            30,
            fundamental * 0.3
        )
        let ceiling = spectrogram.frequency(
            of: Double(spectrogram.bins - 1)
        )
        var odd = 0.0
        var even = 0.0
        var harmonic = 1

        while fundamental * Double(harmonic) + reach < ceiling,
              harmonic <= 24 {
            let center = fundamental * Double(harmonic)
            let share = band(
                frame: frame,
                from: center - reach,
                to: center + reach
            )

            if harmonic.isMultiple(of: 2) {
                even += share
            } else {
                odd += share
            }

            harmonic += 1
        }

        let covered = min(
            0.9,
            2 * reach / fundamental
        )
        let explained = ((odd + even) / total - covered) / (1 - covered)
        // Half the harmonics carry nothing: the note is an octave higher.
        let hollow = max(
            0,
            0.22 - odd / max(1e-9, odd + even)
        ) / 0.22

        return min(1, max(-0.5, explained - 0.8 * hollow))
    }

    private func band(
        frame: Int,
        from: Double,
        to: Double
    ) -> Double {
        let bins = spectrogram.bins
        let lower = max(
            floor,
            Int(spectrogram.bin(for: from).rounded())
        )
        let upper = min(
            bins - 1,
            Int(spectrogram.bin(for: to).rounded())
        )

        guard upper >= lower else {
            return 0
        }

        let row = frame * (bins + 1)

        return sums[row + upper + 1] - sums[row + lower]
    }
}

private extension LineEvidence {
    /// Peaks in newly arrived sound. Each bin is held against the loudest of
    /// its neighbours a moment before, so a bend or vibrato, which only moves
    /// sound sideways, hardly counts.
    static func strokes(
        samples: [Float],
        sampleRate: Int
    ) throws -> [Stroke] {
        let spectrogram = try Spectrogram(
            samples: samples,
            sampleRate: sampleRate,
            window: 0.032,
            step: 0.0058,
            ceiling: 9_000
        )
        let bins = spectrogram.bins
        let count = spectrogram.count
        let peak = (0..<count).map { frame in
            (0..<bins).reduce(Float(0)) { max($0, spectrogram.magnitude(frame: frame, bin: $1)) }
        }.sorted()

        guard count > 8 else {
            return []
        }

        let gain = 100 / max(peak[count * 9 / 10], 1e-6)
        // Bins of a zero-padded transform overlap: about 25 Hz apart is new.
        let stride = max(1, Int(spectrogram.bin(for: 25)))
        let lines = Array(Swift.stride(from: stride, to: bins, by: stride))
        let rows = (0..<count).map { frame in
            lines.map { log1p(gain * spectrogram.magnitude(frame: frame, bin: $0)) }
        }
        let lag = 3
        let flux = (0..<count).map { frame -> Double in
            guard frame >= lag else {
                return 0
            }

            let before = rows[frame - lag], now = rows[frame]
            var sum: Float = 0

            for index in now.indices {
                let around = before[max(0, index - 1)...min(before.count - 1, index + 1)]

                sum += max(0, now[index] - (around.max() ?? 0))
            }

            return Double(sum) / Double(now.count)
        }
        let scale = max(
            flux.sorted()[count * 95 / 100],
            1e-9
        )
        let reach = 5
        var strokes: [Stroke] = []

        for frame in flux.indices {
            let near = flux[max(0, frame - reach)...min(count - 1, frame + reach)]
            let wide = flux[max(0, frame - 24)...min(count - 1, frame + 24)].sorted()
            let strength = (flux[frame] - wide[wide.count / 2]) / scale

            guard strength > 0.22,
                  flux[frame] == near.max() else {
                continue
            }

            strokes.append(
                // The rise is seen from half a lag before its peak.
                Stroke(
                    time: (Double(frame) - Double(lag) / 2) * spectrogram.hopSeconds,
                    strength: strength
                )
            )
        }

        return strokes
    }
}
