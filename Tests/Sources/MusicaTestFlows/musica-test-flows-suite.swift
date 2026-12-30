import TestFlows

enum MusicaFlowSuite {
    static let suite = TestSuite("musica", title: "Musica flow tests", tests: [
        pitchFlow,
        detectionFlow,
        bufferFlow,
        stabilityFlow,
        transcriptionFlow,
        checkingFlow,
        harmonyFlow,
        fretboardFlow,
        separationFlow,
    ])
}
