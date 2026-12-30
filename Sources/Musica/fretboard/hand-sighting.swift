import Foundation

/// Where the fretting hand was seen for a while, in a video or on a stage.
public struct HandSighting: Sendable, Codable, Hashable {
    public let start: Double
    public let end: Double
    /// Lowest and highest fret the index finger may have been at.
    public let lowest: Int
    public let highest: Int

    public init(
        start: Double,
        end: Double,
        lowest: Int,
        highest: Int
    ) {
        self.start = start
        self.end = end
        self.lowest = lowest
        self.highest = highest
    }

    public func covers(
        _ note: NoteEvent
    ) -> Bool {
        let middle = note.start + note.duration / 2

        return middle >= start && middle < end
    }
}
