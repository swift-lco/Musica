import Accelerate
import Foundation

/// The spectrogram Demucs works on, and the way back to sound.
///
/// Matches `HTDemucs._spec` and `_ispec`: a periodic Hann window of 4096 with a
/// quarter hop, scaled by the root of the size, without the Nyquist bin. Frame
/// `t` is centred half a hop into its own hop.
@_spi(Testing) public struct StemTransform {
    public static let size = 4_096
    public static let hop = 1_024
    public static let bins = size / 2

    private static let lead = hop / 2 * 3

    private let transform: vDSP.FFT<DSPSplitComplex>
    private let window: [Float]

    public init() throws {
        guard let transform = vDSP.FFT(
            log2n: vDSP_Length(Self.size.trailingZeroBitCount),
            radix: .radix2,
            ofType: DSPSplitComplex.self
        ) else {
            throw SeparationError.no_transform
        }

        self.transform = transform
        self.window = (0..<Self.size).map {
            Float(0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(Self.size)))
        }
    }

    public static func frames(
        for count: Int
    ) -> Int {
        (count + hop - 1) / hop
    }

    /// Writes real and imaginary parts, each as `bins` rows of one value per
    /// frame.
    public func forward(
        _ samples: UnsafeBufferPointer<Float>,
        real: UnsafeMutablePointer<Float>,
        imaginary: UnsafeMutablePointer<Float>
    ) {
        let count = samples.count
        let frames = Self.frames(for: count)
        // vDSP's real transform doubles its result.
        let scale = 0.5 / Float(Self.size).squareRoot()
        var frame = [Float](repeating: 0, count: Self.size)
        var re = [Float](repeating: 0, count: Self.bins)
        var im = re

        for time in 0..<frames {
            let start = time * Self.hop - Self.lead

            for offset in 0..<Self.size {
                var position = start + offset

                // The signal is mirrored at both ends.
                if position < 0 {
                    position = -position
                }

                if position >= count {
                    position = 2 * (count - 1) - position
                }

                frame[offset] = samples[position] * window[offset]
            }

            withSplit(&re, &im) { split in
                frame.withUnsafeBytes { bytes in
                    vDSP_ctoz(
                        bytes.bindMemory(to: DSPComplex.self).baseAddress!,
                        2,
                        &split,
                        1,
                        vDSP_Length(Self.bins)
                    )
                }
                transform.forward(
                    input: split,
                    output: &split
                )
            }

            // The first imaginary slot carries the Nyquist bin.
            im[0] = 0

            for bin in 0..<Self.bins {
                real[bin * frames + time] = re[bin] * scale
                imaginary[bin * frames + time] = im[bin] * scale
            }
        }
    }

    /// Adds the sound of a spectrogram to `output`.
    public func inverse(
        real: UnsafePointer<Float>,
        imaginary: UnsafePointer<Float>,
        addingTo output: UnsafeMutableBufferPointer<Float>
    ) {
        let count = output.count
        let frames = Self.frames(for: count)
        // Squared Hann windows a quarter apart add up to 1.5 everywhere.
        let scale = 1 / Float(Self.size).squareRoot() / 1.5
        var frame = [Float](repeating: 0, count: Self.size)
        var re = [Float](repeating: 0, count: Self.bins)
        var im = re

        for time in 0..<frames {
            for bin in 0..<Self.bins {
                re[bin] = real[bin * frames + time]
                im[bin] = imaginary[bin * frames + time]
            }

            im[0] = 0

            withSplit(&re, &im) { split in
                transform.inverse(
                    input: split,
                    output: &split
                )
                frame.withUnsafeMutableBytes { bytes in
                    vDSP_ztoc(
                        &split,
                        1,
                        bytes.bindMemory(to: DSPComplex.self).baseAddress!,
                        2,
                        vDSP_Length(Self.bins)
                    )
                }
            }

            let start = time * Self.hop - Self.lead

            for offset in max(0, -start)..<min(Self.size, count - start) {
                output[start + offset] += frame[offset] * window[offset] * scale
            }
        }
    }

    private func withSplit(
        _ real: inout [Float],
        _ imaginary: inout [Float],
        _ body: (inout DSPSplitComplex) -> Void
    ) {
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(
                    realp: real.baseAddress!,
                    imagp: imaginary.baseAddress!
                )

                body(&split)
            }
        }
    }
}
