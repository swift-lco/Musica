import Foundation
@_spi(Testing) import MusicaSeparation
import TestFlows

/// The network itself is compared with Demucs when it is converted; it is too
/// large to ship with the tests.
extension MusicaFlowSuite {
    static var separationFlow: Test {
        Test(
            "separation",
            tags: [
                "separation",
            ]
        ) {
            Step("the transform gives the sound back") {
                let samples = (0..<50_000).map { index in
                    Float(sin(Double(index) * 0.031) * 0.4 + sin(Double(index) * 0.37) * 0.2)
                }
                let transform = try StemTransform()
                let plane = StemTransform.bins * StemTransform.frames(for: samples.count)
                var real = [Float](repeating: 0, count: plane)
                var imaginary = real
                var output = [Float](repeating: 0, count: samples.count)

                samples.withUnsafeBufferPointer { samples in
                    transform.forward(samples, real: &real, imaginary: &imaginary)
                }
                output.withUnsafeMutableBufferPointer { output in
                    transform.inverse(real: real, imaginary: imaginary, addingTo: output)
                }

                // Demucs leaves out two frames at each end, so the outer edges
                // fade. The separator's windows overlap there.
                let inside = StemTransform.size..<samples.count - StemTransform.size
                let error = inside.map { abs(samples[$0] - output[$0]) }.max() ?? 1

                try Expect.true(
                    error < 0.001,
                    "transform.round-trip"
                )
            }

            Step("resampling keeps length and level") {
                let tone = (0..<48_000).map { index in
                    Float(0.5 * sin(2 * .pi * 440 * Double(index) / 48_000))
                }
                let audio = try StereoAudio(
                    left: tone,
                    right: tone,
                    sampleRate: 48_000
                ).resampled(
                    to: 44_100
                )

                try Expect.approximatelyEqual(
                    Double(audio.count),
                    44_100,
                    tolerance: 64,
                    "resample.length"
                )
                try Expect.approximatelyEqual(
                    Double(audio.peak),
                    0.5,
                    tolerance: 0.02,
                    "resample.level"
                )
            }

            Step("names the missing model") {
                let nowhere = URL(fileURLWithPath: "/nowhere/model.mlmodelc")
                var message = ""

                do {
                    _ = try StemSeparator(model: nowhere)
                } catch {
                    message = (error as? LocalizedError)?.errorDescription ?? ""
                }

                try Expect.true(
                    message.contains("/nowhere/model.mlmodelc"),
                    "model.missing"
                )
            }
        }
    }
}
