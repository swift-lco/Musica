import Foundation
import Musica
import MusicaPractice

struct SoloSummary {
    let report: SoloReport
    let changes: [LineRefiner.Change]

    var text: String {
        var lines = [
            "\(report.notes.count) notes, \(report.bass.count) bass notes, tuned \(signed(report.detune)) cents from reference",
            "",
            "key",
        ]

        lines += report.keys.map { key in
            "  \(key.scale.name.padding(toLength: 18, withPad: " ", startingAt: 0)) fit \(decimal(key.score, 2))  in scale \(Int((key.coverage * 100).rounded()))%"
        }
        lines += ["", "through time"]
        lines += report.sections.map { section in
            "  \(clock(section.start)) - \(clock(section.end))  \(section.estimate.scale.name)"
        }
        lines += ["", "tuning (effort of the easiest fingering, notes out of reach)"]
        lines += report.fingerings.filter {
            $0.preference == .natural
        }.map {
            "  \($0.tuning.padding(toLength: 10, withPad: " ", startingAt: 0)) \(decimal($0.placement.cost, 0))  \($0.missing)"
        }
        lines += ["", "notes (string from the thinnest = 1)"]

        let fingering = report.fingerings[0]

        for (note, step) in zip(report.notes, fingering.placement.steps) {
            let place = step.map {
                "\(fingering.strings.count - $0.position.string):\($0.position.fret)"
            } ?? "-"

            lines.append(
                "  \(clock(note.start))  \(decimal(note.duration, 2))s  \(note.note.name.padding(toLength: 4, withPad: " ", startingAt: 0)) \(place.padding(toLength: 5, withPad: " ", startingAt: 0)) \(note.attack == .legato ? "~" : " ") \(note.gestures.map(describe).joined(separator: ", "))"
            )
        }

        lines += ["", "changed after checking against the recording"]
        lines += changes.sorted { $0.start < $1.start }.map { change in
            "  \(clock(change.start)) - \(clock(change.end))  \(names(change.before)) -> \(names(change.after))"
        }
        lines += ["", "check by ear (share of readings that agree)"]
        lines += report.notes.filter(\.isDoubtful).map {
            "  \(clock($0.start))  \($0.note.name)  \(decimal(($0.agreement ?? 0) * 100, 0))%"
        }
        lines += ["", "may be missing"]
        lines += report.candidates.map {
            "  \(clock($0.start))  \($0.note.name)  \(decimal(($0.agreement ?? 0) * 100, 0))%"
        }

        return lines.joined(separator: "\n")
    }
}

private extension SoloSummary {
    func describe(
        _ gesture: NoteGesture
    ) -> String {
        switch gesture.kind {
        case .bend(let amount): return "bend \(decimal(amount, 1)) in \(decimal(gesture.duration, 2))s"
        case .prebend(let amount): return "prebend \(decimal(amount, 1))"
        case .release(let amount): return "release to \(decimal(amount, 1))"
        case .vibrato(let rate, let depth): return "vibrato \(decimal(rate, 1)) Hz \(Int(depth)) cents"
        case .slide(let note): return "slide to \(note.name)"
        }
    }

    func names(
        _ notes: [NoteEvent]
    ) -> String {
        notes.isEmpty
            ? "nothing"
            : notes.map(\.note.name).joined(separator: " ")
    }

    func clock(
        _ seconds: Double
    ) -> String {
        Clock.text(report.origin + seconds)
    }

    func decimal(
        _ value: Double,
        _ digits: Int
    ) -> String {
        String(format: "%.\(digits)f", value)
    }

    func signed(
        _ value: Double
    ) -> String {
        String(format: "%+.0f", value)
    }
}
