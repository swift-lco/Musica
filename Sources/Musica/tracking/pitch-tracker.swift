import Foundation

/// Follows the leading melodic line through a recording.
///
/// Each frame scores every candidate pitch by its harmonics, then one path is
/// chosen through all frames: gliding is cheap, leaping has a price. That keeps
/// bends and vibrato whole where a frame-by-frame detector would flicker.
public struct PitchTracker: Sendable {
    public let options: PitchTrackingOptions

    public init(
        options: PitchTrackingOptions = .guitar
    ) {
        self.options = options
    }

    public func track(
        samples: [Float],
        sampleRate: Int
    ) throws -> PitchTrack {
        guard options.highest > options.lowest,
              options.resolution > 0 else {
            throw MusicaError.invalidPitchRange(
                lowest: options.lowest,
                highest: options.highest
            )
        }

        let spectrogram = try Spectrogram(
            samples: samples,
            sampleRate: sampleRate,
            window: options.window
        )

        guard spectrogram.count > 0 else {
            return PitchTrack(
                hop: spectrogram.hopSeconds,
                frames: []
            )
        }

        let scores = PitchSalience(
            spectrogram: spectrogram,
            options: options
        )
        let path = PitchPath(
            scores: scores,
            options: options
        ).indices

        let levels = (0..<spectrogram.count).map { frame in
            20 * log10(
                Double(spectrogram.level(frame: frame)) + 1e-6
            )
        }

        let frames = path.enumerated().map { frame, index in
            let before = levels[max(0, frame - 4)...max(0, frame - 1)].min() ?? 0

            return PitchTrack.Frame(
                pitch: index.map {
                    refined(
                        pitch: scores.pitch(at: $0),
                        frame: frame,
                        spectrogram: spectrogram
                    )
                },
                strength: index.map {
                    Double(scores.score(frame: frame, index: $0))
                } ?? 0,
                rise: levels[frame] - before
            )
        }

        return PitchTrack(
            hop: spectrogram.hopSeconds,
            frames: frames
        )
    }
}

private extension PitchTracker {
    /// Averages the exact peak positions of the first harmonics.
    func refined(
        pitch: Double,
        frame: Int,
        spectrogram: Spectrogram
    ) -> Double {
        let fundamental = PitchMath.frequency(
            forPitch: pitch,
            standard: options.standard
        )
        var sum = 0.0
        var weight = 0.0

        for harmonic in 1...6 {
            let center = spectrogram.bin(
                for: fundamental * Double(harmonic)
            )
            let reach = max(
                2,
                Int(center * 0.012)
            )
            let lower = Int(center.rounded()) - reach
            let upper = Int(center.rounded()) + reach

            guard lower > 1,
                  upper + 1 < spectrogram.bins else {
                break
            }

            var peak = lower

            for bin in lower...upper
            where spectrogram.magnitude(frame: frame, bin: bin)
                > spectrogram.magnitude(frame: frame, bin: peak) {
                peak = bin
            }

            guard peak != lower,
                  peak != upper else {
                continue
            }

            let left = log(Double(spectrogram.magnitude(frame: frame, bin: peak - 1)) + 1e-12)
            let middle = log(Double(spectrogram.magnitude(frame: frame, bin: peak)) + 1e-12)
            let right = log(Double(spectrogram.magnitude(frame: frame, bin: peak + 1)) + 1e-12)
            let curvature = left - 2 * middle + right

            guard curvature < 0 else {
                continue
            }

            let position = Double(peak) + 0.5 * (left - right) / curvature

            guard let value = PitchMath.midiValue(
                for: spectrogram.frequency(of: position) / Double(harmonic),
                standard: options.standard
            ) else {
                continue
            }

            // A higher harmonic pins the pitch down more finely.
            let share = Double(spectrogram.magnitude(frame: frame, bin: peak)) * Double(harmonic)

            sum += value * share
            weight += share
        }

        return weight > 0
            ? sum / weight
            : pitch
    }
}
