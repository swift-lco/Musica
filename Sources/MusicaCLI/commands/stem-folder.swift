import Foundation
import MusicaSeparation

/// The files `separate` leaves and `solo` picks up.
struct StemFolder {
    static let mix = "mix.flac"
    static let backing = "without-guitar.flac"

    let url: URL

    init(
        _ url: URL
    ) {
        self.url = url
    }

    static func file(
        _ stem: Stem
    ) -> String {
        "\(stem.rawValue).flac"
    }

    /// What the practice page offers to listen to.
    static let playable = [
        "full band=\(mix)",
        "guitar alone=\(file(.guitar))",
        "band without guitar=\(backing)",
    ]

    func path(
        _ name: String
    ) -> String {
        url.appendingPathComponent(name).path
    }

    func write(
        mix: StereoAudio,
        stems: [Stem: StereoAudio]
    ) throws {
        var backing = StereoAudio(
            left: Array(repeating: 0, count: mix.count),
            right: Array(repeating: 0, count: mix.count),
            sampleRate: mix.sampleRate
        )

        for (stem, audio) in stems where stem != .guitar {
            for index in 0..<audio.count {
                backing.left[index] += audio.left[index]
                backing.right[index] += audio.right[index]
            }
        }

        // One gain for all files keeps their balance; FLAC clips above 1.
        let files = [(Self.mix, mix), (Self.backing, backing)]
            + stems.map { (Self.file($0.key), $0.value) }
        let peak = files.map(\.1.peak).max() ?? 0
        let gain = peak > 0.999 ? 0.999 / peak : 1

        for (name, audio) in files {
            try audio.writeFLAC(
                to: url.appendingPathComponent(name),
                gain: gain
            )
        }
    }
}
