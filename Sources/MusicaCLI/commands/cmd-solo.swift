import Arguments
import Foundation
import Musica
import MusicaPractice
import Readers
import Writers

/// Transcribes a lead line and writes a page to practise it with.
enum SoloCommand: ParsedArgumentCommand {
    static let name = "solo"

    static func run(
        _ options: SoloOptions,
        invocation: ParsedInvocation
    ) async throws {
        let standard = try PitchStandard(
            a4: options.a4
        )
        let from = try Clock.seconds(options.from) ?? 0
        let to = try Clock.seconds(options.to)
        let origin = try Clock.seconds(options.origin) ?? from

        let recording = try await Recording.read(
            options.guitar,
            from: from,
            to: to
        )
        var tracking = PitchTrackingOptions.guitar

        tracking.standard = standard

        let guitar = try LineReader(
            tracking: tracking
        ).read(
            samples: recording.samples,
            sampleRate: recording.sampleRate
        )
        var bass: [NoteEvent] = []

        if let path = options.bass {
            bass = try await line(
                in: path,
                from: from,
                to: to,
                standard: standard,
                tracking: .bass
            )
        }

        let transcription = SoloTranscription(
            title: options.title ?? "Solo",
            origin: origin,
            duration: guitar.duration,
            notes: guitar.notes,
            bass: bass,
            candidates: guitar.candidates,
            sightings: try options.hands.map(sightings) ?? []
        )
        let report = try SoloReport(
            transcription,
            audio: options.play.map(audio),
            audioOffset: from
        )

        print(
            SoloSummary(
                report: report,
                changes: guitar.changes
            ).text
        )

        if let page = options.output {
            try write(
                try SoloPage(report: report).html(),
                to: page
            )
            print("page: \(page)")
        }

        if let json = options.json {
            let encoder = JSONEncoder()

            encoder.outputFormatting = [
                .sortedKeys,
            ]
            try write(
                String(decoding: try encoder.encode(transcription), as: UTF8.self),
                to: json
            )
            print("json: \(json)")
        }
    }

    private static func sightings(
        _ path: String
    ) throws -> [HandSighting] {
        try JSONDecoder().decode(
            [HandSighting].self,
            from: DataFileReader(
                URL(
                    fileURLWithPath: NSString(string: path).expandingTildeInPath
                )
            ).read().data
        )
    }

    private static func audio(
        _ pair: String
    ) throws -> SoloReport.Audio {
        let parts = pair.split(
            separator: "=",
            maxSplits: 1
        )

        guard parts.count == 2 else {
            throw SoloError.invalid_audio(pair)
        }

        return SoloReport.Audio(
            name: String(parts[0]),
            path: String(parts[1])
        )
    }

    private static func line(
        in path: String,
        from: Double,
        to: Double?,
        standard: PitchStandard,
        tracking: PitchTrackingOptions
    ) async throws -> [NoteEvent] {
        let recording = try await Recording.read(
            path,
            from: from,
            to: to
        )
        var tracking = tracking

        tracking.standard = standard

        let track = try PitchTracker(
            options: tracking
        ).track(
            samples: recording.samples,
            sampleRate: recording.sampleRate
        )

        return NoteTranscriber().transcribe(track)
    }

    private static func write(
        _ text: String,
        to path: String
    ) throws {
        // Recordings often live on exFAT drives, which cannot swap files in
        // place. The output can always be made again, so write it directly.
        var options = SafeWriteOptions.overwriteWithoutBackup

        options.atomic = false

        _ = try FileWriter(
            URL(
                fileURLWithPath: NSString(string: path).expandingTildeInPath
            )
        ).write(
            text,
            options: options
        )
    }
}

struct SoloOptions: Sendable, ArgumentParsed {
    typealias ArgumentPayload = Payload

    let guitar: String
    let bass: String?
    let play: [String]
    let from: String?
    let to: String?
    let origin: String?
    let title: String?
    let a4: Double
    let output: String?
    let json: String?
    let hands: String?

    init(
        arguments: Payload
    ) throws {
        let given = URL(
            fileURLWithPath: NSString(string: arguments.guitar).expandingTildeInPath
        )
        let play = arguments.play?
            .split(separator: ",")
            .map(String.init)

        // The folder `separate` leaves holds everything the page needs.
        if !arguments.guitar.isEmpty,
           given.hasDirectoryPath {
            let folder = StemFolder(given)

            self.guitar = folder.path(StemFolder.file(.guitar))
            self.bass = arguments.bass ?? folder.path(StemFolder.file(.bass))
            self.play = play ?? StemFolder.playable
            self.output = arguments.output ?? folder.path("solo.html")
        } else {
            self.guitar = arguments.guitar
            self.bass = arguments.bass
            self.play = play ?? []
            self.output = arguments.output
        }

        self.from = arguments.from
        self.to = arguments.to
        self.origin = arguments.origin
        self.title = arguments.title
        self.a4 = arguments.a4
        self.json = arguments.json
        self.hands = arguments.hands

        guard !guitar.isEmpty else {
            throw SoloError.missing_recording
        }
    }

    struct Payload: ArgumentGroup {
        @Arg(
            "guitar",
            help: "Folder made by `musica separate`, or a recording of the guitar alone.",
            default: ""
        )
        var guitar: String

        @Opt("bass", help: "Bass stem, for the roots under the solo.")
        var bass: String?

        @Opt("play", help: "Audio the page can play, as name=path separated by commas. Relative paths are relative to the page.")
        var play: String?

        @Opt("from", help: "Start in the recording: seconds or m:ss.")
        var from: String?

        @Opt("to", help: "End in the recording: seconds or m:ss.")
        var to: String?

        @Opt("origin", help: "Time to show for the start, when the recording was cut from a longer one.")
        var origin: String?

        @Opt("title", help: "Title of the page.")
        var title: String?

        @Opt("a4", default: 440.0, help: "A4 reference frequency.")
        var a4: Double

        @Opt("output", short: "o", help: "Write the practice page here; in the folder by default.")
        var output: String?

        @Opt("json", help: "Write the notes here, for a page made elsewhere.")
        var json: String?

        @Opt("hands", help: "JSON list of where the hand was seen: start, end, lowest and highest fret of the index finger.")
        var hands: String?

        init() {}
    }
}

enum SoloError: Error, LocalizedError {
    case missing_recording
    case invalid_time(String)
    case invalid_audio(String)
    case empty(String)

    var errorDescription: String? {
        switch self {
        case .missing_recording:
            return "Give the recording of the solo."

        case .invalid_time(let value):
            return "Not a time: \(value). Use seconds or m:ss."

        case .invalid_audio(let value):
            return "Not a name=path pair: \(value)."

        case .empty(let path):
            return "No audio in that range of \(path)."
        }
    }
}

enum Clock {
    static func seconds(
        _ text: String?
    ) throws -> Double? {
        guard let text else {
            return nil
        }

        return try text.split(
            separator: ":",
            omittingEmptySubsequences: false
        ).reduce(0) { total, part in
            guard let value = Double(part),
                  value >= 0 else {
                throw SoloError.invalid_time(text)
            }

            return total * 60 + value
        }
    }

    static func text(
        _ seconds: Double
    ) -> String {
        String(
            format: "%d:%05.2f",
            Int(seconds) / 60,
            seconds.truncatingRemainder(dividingBy: 60)
        )
    }
}
