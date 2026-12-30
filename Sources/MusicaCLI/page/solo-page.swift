import Foundation

/// A self-contained page to practise a transcribed solo with.
struct SoloPage {
    let report: SoloReport

    func html() throws -> String {
        let encoder = JSONEncoder()

        encoder.outputFormatting = [
            .sortedKeys,
        ]

        let data = String(
            decoding: try encoder.encode(report),
            as: UTF8.self
        ).replacingOccurrences(
            of: "<",
            with: "\\u003c"
        )
        let title = report.title
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")

        return """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(title)</title>
        <style>\(Self.style)</style>
        </head>
        <body>
        <header><h1>\(title)</h1><p id="about"></p></header>
        \(Self.controls)
        <script type="application/json" id="data">\(data)</script>
        <script>\(Self.script)</script>
        </body>
        </html>
        """
    }
}
