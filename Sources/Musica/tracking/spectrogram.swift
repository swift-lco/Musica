import Accelerate
import Foundation

/// Magnitudes of a short-time Fourier transform, one row per hop.
public struct Spectrogram: Sendable {
    public let sampleRate: Int
    public let hop: Int
    public let size: Int
    public let bins: Int
    public let count: Int

    let magnitudes: [Float]

    /// `window` is the length of the analysed slice in seconds. Shorter follows
    /// fast bends more closely, longer separates low notes better.
    public init(
        samples: [Float],
        sampleRate: Int,
        window: Double = 0.07,
        step: Double = 0.0116,
        ceiling: Double = 9_000
    ) throws {
        guard sampleRate > 0 else {
            throw MusicaError.invalidSampleRate(
                sampleRate
            )
        }

        let length = Int(
            window * Double(sampleRate)
        )

        guard length > 16 else {
            throw MusicaError.invalidWindow(
                length
            )
        }

        var size = 1_024

        while size < length * 4 {
            size *= 2
        }

        let half = size / 2
        let hop = max(
            1,
            Int(step * Double(sampleRate))
        )
        let bins = min(
            half,
            Int(ceiling * Double(size) / Double(sampleRate))
        )
        let count = samples.count / hop

        guard let transform = vDSP.FFT(
            log2n: vDSP_Length(size.trailingZeroBitCount),
            radix: .radix2,
            ofType: DSPSplitComplex.self
        ) else {
            throw MusicaError.invalidWindow(
                size
            )
        }

        let shape = vDSP.window(
            ofType: Float.self,
            usingSequence: .hanningDenormalized,
            count: length,
            isHalfWindow: false
        )
        // vDSP's real transform is scaled by two; a full-scale sine reads 1.
        let scale = 1 / (Float(length) / 2)

        var magnitudes = [Float](
            repeating: 0,
            count: count * bins
        )
        var frame = [Float](
            repeating: 0,
            count: size
        )
        var real = [Float](
            repeating: 0,
            count: half
        )
        var imaginary = real
        var row = real

        for index in 0..<count {
            let start = index * hop - length / 2

            for offset in 0..<length {
                let position = start + offset

                frame[offset] = position >= 0 && position < samples.count
                    ? samples[position] * shape[offset]
                    : 0
            }

            real.withUnsafeMutableBufferPointer { real in
                imaginary.withUnsafeMutableBufferPointer { imaginary in
                    var split = DSPSplitComplex(
                        realp: real.baseAddress!,
                        imagp: imaginary.baseAddress!
                    )

                    frame.withUnsafeBytes { bytes in
                        vDSP_ctoz(
                            bytes.bindMemory(to: DSPComplex.self).baseAddress!,
                            2,
                            &split,
                            1,
                            vDSP_Length(half)
                        )
                    }

                    transform.forward(
                        input: split,
                        output: &split
                    )
                    split.imagp[0] = 0
                    vDSP.absolute(
                        split,
                        result: &row
                    )
                }
            }

            for bin in 0..<bins {
                magnitudes[index * bins + bin] = row[bin] * scale
            }
        }

        self.sampleRate = sampleRate
        self.hop = hop
        self.size = size
        self.bins = bins
        self.count = count
        self.magnitudes = magnitudes
    }

    public var hopSeconds: Double {
        Double(hop) / Double(sampleRate)
    }

    public func bin(
        for frequency: Double
    ) -> Double {
        frequency * Double(size) / Double(sampleRate)
    }

    public func frequency(
        of bin: Double
    ) -> Double {
        bin * Double(sampleRate) / Double(size)
    }

    public func magnitude(
        frame: Int,
        bin: Int
    ) -> Float {
        magnitudes[frame * bins + bin]
    }

    /// Root of the summed squared magnitudes of a frame.
    public func level(
        frame: Int
    ) -> Float {
        let start = frame * bins

        return vDSP.sumOfSquares(
            magnitudes[start..<start + bins]
        ).squareRoot()
    }
}
