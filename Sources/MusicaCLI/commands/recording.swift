import Foundation
import MediaAV
import MediaCore
import MusicaSeparation

struct Recording: Sendable {
    let samples: [Float]
    let sampleRate: Int

    /// Reads a range of a file as mono samples.
    static func read(
        _ path: String,
        from: Double,
        to: Double?
    ) async throws -> Recording {
        let audio = try await stereo(
            path,
            from: from,
            to: to
        )

        return Recording(
            samples: zip(audio.left, audio.right).map { ($0 + $1) / 2 },
            sampleRate: audio.sampleRate
        )
    }

    /// Reads a range of a file; a mono file gets the same sound twice.
    static func stereo(
        _ path: String,
        from: Double,
        to: Double?
    ) async throws -> StereoAudio {
        let collector = Collector(
            from: from,
            to: to
        )

        try await MediaAssetAudioReader().read(
            URL(
                fileURLWithPath: NSString(string: path).expandingTildeInPath
            )
        ) { chunk in
            try collector.append(
                chunk.buffer
            )
        }

        guard !collector.left.isEmpty else {
            throw SoloError.empty(path)
        }

        return StereoAudio(
            left: collector.left,
            right: collector.right,
            sampleRate: collector.sampleRate
        )
    }
}

/// The reader hands over chunks one after another, never at the same time.
private final class Collector: @unchecked Sendable {
    let from: Double
    let to: Double?

    private(set) var left: [Float] = []
    private(set) var right: [Float] = []
    private(set) var sampleRate = 0
    private var position = 0

    init(
        from: Double,
        to: Double?
    ) {
        self.from = from
        self.to = to
    }

    func append(
        _ buffer: MediaAudioBuffer
    ) throws {
        sampleRate = buffer.sampleRate

        let first = try buffer.floatSamples(
            channel: 0
        )
        let second = buffer.channelCount > 1
            ? try buffer.floatSamples(channel: 1)
            : first
        let count = first.count
        let begin = Int(from * Double(sampleRate))
        let end = to.map { Int($0 * Double(sampleRate)) } ?? .max
        let lower = max(0, begin - position)
        let upper = min(count, end - position)

        if lower < upper {
            left += first[lower..<upper]
            right += second[lower..<upper]
        }

        position += count
    }
}
