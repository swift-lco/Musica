import CoreML
import Foundation

/// Splits a mix into its instruments with Demucs' six-stem network.
///
/// Follows `demucs --shifts 0`: windows of 7.8 seconds that overlap a quarter,
/// blended with triangular weights.
public struct StemSeparator {
    public static let sampleRate = 44_100

    /// Samples in one window; fixed by the model.
    static let window = 343_980
    static let overlap = 0.25

    private let model: MLModel
    private let transform: StemTransform

    public init(
        model url: URL = StemSeparator.defaultModel
    ) throws {
        guard (try? url.checkResourceIsReachable()) == true else {
            throw SeparationError.missing_model(url)
        }

        let configuration = MLModelConfiguration()

        configuration.computeUnits = .cpuAndGPU

        let model = try MLModel(
            contentsOf: url,
            configuration: configuration
        )
        let names = Set(model.modelDescription.outputDescriptionsByName.keys)

        guard names == ["spectrum_stems", "wave_stems"] else {
            throw SeparationError.unexpected_model(url)
        }

        self.model = model
        self.transform = try StemTransform()
    }

    public static var defaultModel: URL {
        URL.applicationSupportDirectory
            .appending(path: "musica/htdemucs-6s.mlmodelc")
    }

    /// `progress` receives the finished share, from 0 to 1.
    public func separate(
        _ audio: StereoAudio,
        progress: (Double) -> Void = { _ in }
    ) throws -> [Stem: StereoAudio] {
        let mix = try audio.resampled(
            to: Self.sampleRate
        )
        let count = mix.count

        guard count > 0 else {
            return [:]
        }

        // The network expects a mix of unit loudness.
        let level = Level(mix)
        let channels = [mix.left, mix.right].map { channel in
            channel.map { ($0 - level.mean) / level.deviation }
        }
        let stems = Stem.allCases
        var sums = [[Float]](
            repeating: [Float](repeating: 0, count: count),
            count: stems.count * 2
        )
        var weights = [Float](
            repeating: 0,
            count: count
        )
        let shape = Self.triangle
        let stride = Int(Double(Self.window) * (1 - Self.overlap))

        for offset in Swift.stride(from: 0, to: count, by: stride) {
            let length = min(Self.window, count - offset)
            // A short last window is centred, with real sound before it.
            let lead = (Self.window - length) / 2

            try autoreleasepool {
                let parts = try run(
                    channels,
                    from: offset - lead
                )

                for part in sums.indices {
                    sums[part].withUnsafeMutableBufferPointer { sum in
                        for index in 0..<length {
                            sum[offset + index] += shape[index] * parts[part][lead + index]
                        }
                    }
                }
            }

            for index in 0..<length {
                weights[offset + index] += shape[index]
            }

            progress(
                min(1, Double(offset + stride) / Double(count))
            )
        }

        for part in sums.indices {
            for index in 0..<count {
                sums[part][index] = sums[part][index] / weights[index]
                    * level.deviation + level.mean
            }
        }

        return Dictionary(
            uniqueKeysWithValues: stems.enumerated().map { index, stem in
                (
                    stem,
                    StereoAudio(
                        left: sums[index * 2],
                        right: sums[index * 2 + 1],
                        sampleRate: Self.sampleRate
                    )
                )
            }
        )
    }
}

private extension StemSeparator {
    struct Level {
        let mean: Float
        let deviation: Float

        init(
            _ audio: StereoAudio
        ) {
            let count = Double(audio.count)
            var sum = 0.0
            var squares = 0.0

            for (left, right) in zip(audio.left, audio.right) {
                let middle = Double(left + right) / 2

                sum += middle
                squares += middle * middle
            }

            let mean = sum / count
            let variance = max(0, squares - count * mean * mean) / max(1, count - 1)

            self.mean = Float(mean)
            self.deviation = Float(variance.squareRoot()) + 1e-8
        }
    }

    static var triangle: [Float] {
        let half = window / 2

        return (0..<window).map { index in
            Float(index < half ? index + 1 : window - index) / Float(window - half)
        }
    }

    /// One window: left and right for each stem in turn.
    func run(
        _ channels: [[Float]],
        from start: Int
    ) throws -> [[Float]] {
        let count = channels[0].count
        let frames = StemTransform.frames(for: Self.window)
        let plane = StemTransform.bins * frames
        var mix = [Float](
            repeating: 0,
            count: Self.window * 2
        )
        var spectrum = [Float](
            repeating: 0,
            count: plane * 4
        )

        for channel in 0..<2 {
            for index in max(0, -start)..<min(Self.window, count - start) {
                mix[channel * Self.window + index] = channels[channel][start + index]
            }
        }

        mix.withUnsafeBufferPointer { mix in
            spectrum.withUnsafeMutableBufferPointer { spectrum in
                for channel in 0..<2 {
                    let base = spectrum.baseAddress! + channel * 2 * plane

                    transform.forward(
                        UnsafeBufferPointer(
                            rebasing: mix[channel * Self.window..<(channel + 1) * Self.window]
                        ),
                        real: base,
                        imaginary: base + plane
                    )
                }
            }
        }

        let result = try model.prediction(
            from: MLDictionaryFeatureProvider(
                dictionary: [
                    "spectrum": MLMultiArray(
                        MLShapedArray(
                            scalars: spectrum,
                            shape: [1, 4, StemTransform.bins, frames]
                        )
                    ),
                    "mix": MLMultiArray(
                        MLShapedArray(
                            scalars: mix,
                            shape: [1, 2, Self.window]
                        )
                    ),
                ]
            )
        )

        guard let spectra = result.featureValue(for: "spectrum_stems")?.shapedArrayValue(of: Float.self)?.scalars,
              let waves = result.featureValue(for: "wave_stems")?.shapedArrayValue(of: Float.self)?.scalars,
              waves.count == Stem.allCases.count * 2 * Self.window,
              spectra.count == Stem.allCases.count * 4 * plane else {
            throw SeparationError.unexpected_model(
                Self.defaultModel
            )
        }

        return (0..<Stem.allCases.count * 2).map { part in
            var output = Array(
                waves[part * Self.window..<(part + 1) * Self.window]
            )

            spectra.withUnsafeBufferPointer { spectra in
                output.withUnsafeMutableBufferPointer { output in
                    let base = spectra.baseAddress! + part * 2 * plane

                    transform.inverse(
                        real: base,
                        imaginary: base + plane,
                        addingTo: output
                    )
                }
            }

            return output
        }
    }
}
