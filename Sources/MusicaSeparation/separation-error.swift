import Foundation

public enum SeparationError: Error, Sendable, LocalizedError {
    case missing_model(URL)
    case unexpected_model(URL)
    case cannot_resample(from: Int, to: Int)
    case no_memory
    case no_transform

    public var errorDescription: String? {
        switch self {
        case .missing_model(let url):
            return "No separation model at \(url.path). Build it with Models/convert-htdemucs.py in the Musica package."

        case .unexpected_model(let url):
            return "\(url.path) is not a model made by Models/convert-htdemucs.py."

        case .cannot_resample(let from, let to):
            return "Could not convert the audio from \(from) to \(to) Hz."

        case .no_memory:
            return "Could not hold the audio in memory."

        case .no_transform:
            return "Could not set up the Fourier transform."
        }
    }
}
