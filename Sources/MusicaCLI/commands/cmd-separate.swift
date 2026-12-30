import Arguments
import Foundation
import IO
import MusicaSeparation

/// Splits a song into its instruments, ready for `musica solo`.
enum SeparateCommand: ParsedArgumentCommand {
    static let name = "separate"

    static func run(
        _ options: SeparateOptions,
        invocation: ParsedInvocation
    ) async throws {
        let song = URL(
            fileURLWithPath: NSString(string: options.song).expandingTildeInPath
        )
        let folder = StemFolder(
            options.output.map {
                URL(fileURLWithPath: NSString(string: $0).expandingTildeInPath)
            } ?? song.deletingPathExtension().appendingPathExtension("stems")
        )
        // Load the model first: without it there is no point in reading.
        let separator = try StemSeparator(
            model: options.model.map {
                URL(fileURLWithPath: NSString(string: $0).expandingTildeInPath)
            } ?? StemSeparator.defaultModel
        )
        let mix = try await Recording.stereo(
            options.song,
            from: Clock.seconds(options.from) ?? 0,
            to: Clock.seconds(options.to)
        ).resampled(
            to: StemSeparator.sampleRate
        )
        let started = Date()
        let stems = try separator.separate(mix) { share in
            FileHandle.standardError.write(
                Data("\rseparating \(Int(share * 100))%".utf8)
            )
        }

        FileHandle.standardError.write(
            Data("\n".utf8)
        )
        try FileSystem.default.directory.create(
            folder.url
        )
        try folder.write(
            mix: mix,
            stems: stems
        )

        print(
            String(
                format: "%.0f s of music in %.0f s",
                Double(mix.count) / Double(mix.sampleRate),
                Date().timeIntervalSince(started)
            )
        )
        print("stems: \(folder.url.path)")
        print("next: musica solo '\(folder.url.path)' --from m:ss --to m:ss")
    }
}

struct SeparateOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let song: String
    let from: String?
    let to: String?
    let output: String?
    let model: String?

    init(
        arguments: Payload
    ) throws {
        self.song = arguments.song
        self.from = arguments.from
        self.to = arguments.to
        self.output = arguments.output
        self.model = arguments.model

        guard !song.isEmpty else {
            throw SoloError.missing_recording
        }
    }

    struct Payload: ArgumentGroup {
        @Arg(
            "song",
            help: "Song to split: wav, flac, m4a, mp3 or a video macOS can open.",
            default: ""
        )
        var song: String

        @Opt("from", help: "Start in the song: seconds or m:ss.")
        var from: String?

        @Opt("to", help: "End in the song: seconds or m:ss.")
        var to: String?

        @Opt("output", short: "o", help: "Folder for the stems; next to the song by default.")
        var output: String?

        @Opt("model", help: "Compiled Core ML model to use.")
        var model: String?

        init() {}
    }
}
