import AVFAudio
import Foundation

/// Two channels of equal length in memory.
public struct StereoAudio: Sendable {
    public var left: [Float]
    public var right: [Float]
    public let sampleRate: Int

    public init(
        left: [Float],
        right: [Float],
        sampleRate: Int
    ) {
        precondition(left.count == right.count)
        self.left = left
        self.right = right
        self.sampleRate = sampleRate
    }

    public var count: Int {
        left.count
    }

    public var peak: Float {
        max(
            left.reduce(0) { max($0, abs($1)) },
            right.reduce(0) { max($0, abs($1)) }
        )
    }

    public func resampled(
        to rate: Int
    ) throws -> StereoAudio {
        guard rate != sampleRate,
              count > 0 else {
            return self
        }

        guard let source = format(sampleRate),
              let target = format(rate),
              let converter = AVAudioConverter(from: source, to: target),
              let output = AVAudioPCMBuffer(
                pcmFormat: target,
                frameCapacity: AVAudioFrameCount(
                    (Double(count) * Double(rate) / Double(sampleRate)).rounded(.up)
                )
              ) else {
            throw SeparationError.cannot_resample(
                from: sampleRate,
                to: rate
            )
        }

        converter.sampleRateConverterAlgorithm = AVSampleRateConverterAlgorithm_Mastering
        converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue

        nonisolated(unsafe) let input = try buffer()
        nonisolated(unsafe) var given = false
        var failure: NSError?

        let status = converter.convert(
            to: output,
            error: &failure
        ) { _, state in
            if given {
                state.pointee = .endOfStream
                return nil
            }

            given = true
            state.pointee = .haveData

            return input
        }

        guard status != .error,
              let channels = output.floatChannelData else {
            throw failure ?? SeparationError.cannot_resample(
                from: sampleRate,
                to: rate
            )
        }

        let frames = Int(output.frameLength)

        return StereoAudio(
            left: Array(UnsafeBufferPointer(start: channels[0], count: frames)),
            right: Array(UnsafeBufferPointer(start: channels[1], count: frames)),
            sampleRate: rate
        )
    }

    /// Encodes the audio as 24-bit FLAC, replacing what is there.
    public func writeFLAC(
        to url: URL,
        gain: Float = 1
    ) throws {
        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatFLAC,
                AVSampleRateKey: sampleRate,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitDepthHintKey: 24,
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )

        try file.write(
            from: buffer(gain: gain)
        )
        file.close()
    }
}

private extension StereoAudio {
    func format(
        _ rate: Int
    ) -> AVAudioFormat? {
        AVAudioFormat(
            standardFormatWithSampleRate: Double(rate),
            channels: 2
        )
    }

    func buffer(
        gain: Float = 1
    ) throws -> AVAudioPCMBuffer {
        guard let format = format(sampleRate),
              let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(count)
              ),
              let channels = buffer.floatChannelData else {
            throw SeparationError.no_memory
        }

        buffer.frameLength = AVAudioFrameCount(count)

        for index in 0..<count {
            channels[0][index] = left[index] * gain
            channels[1][index] = right[index] * gain
        }

        return buffer
    }
}
