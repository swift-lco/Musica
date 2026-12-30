import Foundation

/// Harmonic evidence for every candidate pitch in every frame.
struct PitchSalience {
    let lowest: Double
    let resolution: Double
    let width: Int
    let count: Int

    private var values: [Float]

    init(
        spectrogram: Spectrogram,
        options: PitchTrackingOptions
    ) {
        let lowest = Double(options.lowest.value)
        let resolution = options.resolution
        let width = Int(
            (Double(options.highest.value) - lowest) / resolution
        ) + 1
        let count = spectrogram.count
        let bins = spectrogram.bins

        struct Tap {
            let bin: Int
            let fraction: Float
        }

        func tap(
            _ index: Int,
            multiple: Double
        ) -> Tap? {
            let position = spectrogram.bin(
                for: PitchMath.frequency(
                    forPitch: lowest + Double(index) * resolution,
                    standard: options.standard
                ) * multiple
            )
            let bin = Int(position)

            guard bin + 1 < bins else {
                return nil
            }

            return Tap(
                bin: bin,
                fraction: Float(position - Double(bin))
            )
        }

        let harmonics = max(6, options.harmonics)
        let weights = (0..<harmonics).map {
            Float(pow(0.84, Double($0)))
        }
        let whole = (0..<width).map { index in
            (1...harmonics).map { tap(index, multiple: Double($0)) }
        }
        let halves = (0..<width).map { index in
            (1...harmonics).map { tap(index, multiple: Double($0) - 0.5) }
        }

        // Loudness is judged against the recording's own peaks.
        let peaks = (0..<count).map { frame in
            (0..<bins).reduce(Float(0)) {
                max($0, spectrogram.magnitude(frame: frame, bin: $1))
            }
        }.sorted()
        let reference = max(
            peaks[count * 9 / 10],
            1e-6
        )
        let gain = 25 / reference

        var values = [Float](
            repeating: 0,
            count: width * count
        )
        var row = [Float](
            repeating: 0,
            count: bins
        )

        func read(
            _ tap: Tap?
        ) -> Float {
            guard let tap else {
                return 0
            }

            return row[tap.bin] * (1 - tap.fraction)
                + row[tap.bin + 1] * tap.fraction
        }

        for frame in 0..<count {
            for bin in 0..<bins {
                row[bin] = log1p(
                    gain * spectrogram.magnitude(frame: frame, bin: bin)
                )
            }

            for index in 0..<width {
                var score: Float = 0
                var odd: Float = 0
                var even: Float = 0

                for harmonic in 0..<harmonics {
                    let level = read(whole[index][harmonic])

                    score += weights[harmonic] * level
                    score -= 0.7 * weights[harmonic] * read(halves[index][harmonic])

                    if harmonic < 6 {
                        if harmonic.isMultiple(of: 2) {
                            odd += level
                        } else {
                            even += level
                        }
                    }
                }

                // Only even harmonics present: the note is an octave higher.
                score -= 1.2 * max(0, even - odd)
                values[frame * width + index] = max(0, score)
            }
        }

        let best = (0..<count).map { frame in
            values[frame * width..<(frame + 1) * width].max() ?? 0
        }.sorted()
        let norm = max(
            best[count * 9 / 10],
            1e-6
        )

        for index in values.indices {
            values[index] /= norm
        }

        self.lowest = lowest
        self.resolution = resolution
        self.width = width
        self.count = count
        self.values = values
    }

    func score(
        frame: Int,
        index: Int
    ) -> Float {
        values[frame * width + index]
    }

    func pitch(
        at index: Int
    ) -> Double {
        lowest + Double(index) * resolution
    }
}
