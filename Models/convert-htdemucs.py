"""Converts Demucs' htdemucs_6s to the Core ML model `musica separate` runs.

Needed once per machine that builds the model, never to run it:

    python3.13 -m venv venv
    venv/bin/pip install demucs coremltools torch==2.7.0 torchaudio==2.7.0 "numpy<2.4"
    venv/bin/python convert-htdemucs.py htdemucs-6s.mlpackage
    xcrun coremlcompiler compile htdemucs-6s.mlpackage \\
        ~/Library/Application\\ Support/musica/

coremlcompiler comes with Xcode, not with the Command Line Tools; set
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer when it is not found.

The Fourier transforms stay outside the model: Core ML has no complex tensors.
`StemSeparator` computes the spectrogram, runs the network, turns its
spectrogram output back into sound and adds its waveform output.

Demucs is by Meta Platforms (MIT), https://github.com/adefossez/demucs.
"""

import sys

import coremltools as ct
import numpy as np
import torch
from demucs.pretrained import get_model


class Network(torch.nn.Module):
    """HTDemucs.forward between its two transforms."""

    def __init__(self, model):
        super().__init__()
        self.model = model
        self.spectrum = None

    def forward(self, spectrum, mix):
        model = self.model
        kept = {}

        # Feed the given spectrogram in and take the output one out, so that
        # Demucs' own forward stays the single definition of the network.
        model._spec = lambda _: None
        model._magnitude = lambda _: spectrum

        def mask(_, output):
            kept["spectrum"] = output
            return output

        model._mask = mask
        model._ispec = lambda _, length: torch.zeros(1)
        wave = model(mix)
        return kept["spectrum"].flatten(1, 2), wave.flatten(1, 2)


def main():
    output = sys.argv[1]
    # The fused attention operator has no Core ML counterpart.
    torch.backends.mha.set_fastpath_enabled(False)
    bag = get_model("htdemucs_6s")
    model = bag.models[0].eval()
    length = int(model.segment * model.samplerate)

    torch.manual_seed(0)
    mix = torch.randn(1, 2, length) * 0.1
    whole = model(mix)
    spectrum = model._magnitude(model._spec(mix))
    transform = type(model)._ispec, type(model)._mask

    network = Network(model).eval()

    with torch.no_grad():
        freq, wave = network(spectrum, mix)
        stems = len(model.sources)
        shaped = freq.view(1, stems, 4, *freq.shape[-2:])
        rebuilt = transform[0](model, transform[1](model, None, shaped), length)
        rebuilt = rebuilt + wave.view(1, stems, 2, length)
        print("split network against demucs, largest difference:",
              float((rebuilt - whole).abs().max()))
        traced = torch.jit.trace(network, (spectrum, mix), check_trace=False)

    converted = ct.convert(
        traced,
        inputs=[
            ct.TensorType("spectrum", spectrum.shape, dtype=np.float32),
            ct.TensorType("mix", mix.shape, dtype=np.float32),
        ],
        outputs=[
            ct.TensorType("spectrum_stems", dtype=np.float32),
            ct.TensorType("wave_stems", dtype=np.float32),
        ],
        minimum_deployment_target=ct.target.macOS15,
        # Half precision is as good on the GPU but far off on the CPU.
        compute_precision=ct.precision.FLOAT32,
    )
    converted.short_description = "HTDemucs 6 stems, without its Fourier transforms."
    converted.author = "Meta Platforms (Demucs)"
    converted.license = "MIT"
    converted.user_defined_metadata["stems"] = ",".join(model.sources)
    converted.user_defined_metadata["samplerate"] = str(model.samplerate)
    converted.save(output)

    for unit in (ct.ComputeUnit.CPU_AND_GPU, ct.ComputeUnit.CPU_ONLY):
        loaded = ct.models.MLModel(output, compute_units=unit)
        result = loaded.predict({"spectrum": spectrum.detach().numpy(), "mix": mix.numpy()})
        for name, expected in (("spectrum_stems", freq), ("wave_stems", wave)):
            expected = expected.numpy()
            error = np.sqrt(np.mean((result[name] - expected) ** 2) / np.mean(expected ** 2))
            print(unit.name, name, "error", f"{20 * np.log10(error):.0f} dB")


if __name__ == "__main__":
    main()
