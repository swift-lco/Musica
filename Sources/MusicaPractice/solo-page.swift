import Foundation

/// A page to practise a transcribed solo with: whole, or as parts for
/// another page to hold (`style`, `markup()`, `script`).
public struct SoloPage: Sendable {
    public let report: SoloReport

    public init(
        report: SoloReport
    ) {
        self.report = report
    }

    /// The practice panel with its data; `script` brings it to life.
    public func markup() throws -> String {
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

        return """
        <div class="solo">
        <p id="solo-about"></p>
        \(Self.controls)
        <script type="application/json" id="solo-data">\(data)</script>
        </div>
        """
    }

    public func html() throws -> String {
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
        <style>
        body { margin:0 auto; padding:18px 22px 40px; max-width:1500px; background:#14161a; color:#e8e6e1; font:15px/1.45 system-ui,sans-serif; }
        h1 { font-size:21px; margin:0 18px; font-weight:650; }
        \(Self.style)
        </style>
        </head>
        <body>
        <h1>\(title)</h1>
        \(try markup())
        <script>\(Self.script)</script>
        </body>
        </html>
        """
    }
}
