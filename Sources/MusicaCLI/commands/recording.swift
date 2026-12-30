import Foundation
import MediaAV
import MediaCore

struct Recording: Sendable {
    let samples: [Float]
    let sampleRate: Int

    /// Reads a range of a file as mono samples.
    static func read(
        _ path: String,
        from: Double,
        to: Double?
    ) async throws -> Recording {
        let collector = Collector(
            from: from,
            to: to
        )

        try await MediaAssetAudioReader().read(
            URL(
                fileURLWithPath: NSString(string: path).expandingTildeInPath
            )
        ) { chunk in
            collector.append(
                chunk.buffer
            )
        }

        guard !collector.samples.isEmpty else {
            throw SoloError.empty(path)
        }

        return Recording(
            samples: collector.samples,
            sampleRate: collector.sampleRate
        )
    }
}

/// The reader hands over chunks one after another, never at the same time.
private final class Collector: @unchecked Sendable {
    let from: Double
    let to: Double?

    private(set) var samples: [Float] = []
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
    ) {
        sampleRate = buffer.sampleRate

        let mono = buffer.monoFloatSamples()
        let first = Int(from * Double(sampleRate))
        let last = to.map { Int($0 * Double(sampleRate)) } ?? .max
        let lower = max(0, first - position)
        let upper = min(mono.count, last - position)

        if lower < upper {
            samples += mono[lower..<upper]
        }

        position += mono.count
    }
}
