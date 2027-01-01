"""One local CPU model, one in-memory request at a time. No network or file output."""
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys

import numpy as np
import onnxruntime as ort
from kokoro_onnx import Kokoro


def checked(name, sha256):
    path = Path(sys.argv[1]) / name
    with path.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != sha256:
            raise ValueError("Model checksum mismatch")
    return str(path)


def phonemize(tokenizer, text):
    # The Python phonemizer clones a shared library into a temporary
    # directory. Use eSpeak NG's packaged executable on hardened hosts
    # so /tmp can remain noexec. Input never appears in process listings.
    command = "/usr/bin/espeak-ng"
    if not Path(command).is_file():
        return tokenizer.phonemize(text, "en-gb")
    ipa = subprocess.run(
        [command, "-q", "--ipa=3", "-v", "en-gb", "--stdin"],
        input=text.encode("utf-8"), stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        timeout=2, check=True,
    ).stdout.decode("utf-8")
    return "".join(c for c in " ".join(ipa.split()) if c in tokenizer.vocab).strip()


def main():
    model = checked("kokoro-v1.0.int8.onnx", "6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb")
    voices = checked("voices-v1.0.bin", "bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d")
    ort.disable_telemetry_events()
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 2
    opts.inter_op_num_threads = 1
    session = ort.InferenceSession(model, opts, providers=["CPUExecutionProvider"])
    kokoro = Kokoro.from_session(session, voices)
    while line := sys.stdin.buffer.readline(4096):
        req = json.loads(line)
        if req['voice'] not in ('bf_emma', 'bf_isabella') or not 0.75 <= req['speed'] <= 1.25:
            raise ValueError("Invalid voice settings")
        phonemes = phonemize(kokoro.tokenizer, req['text'])
        if not 1 <= len(phonemes) <= 400:
            raise ValueError("Unsupported phoneme length")
        samples, rate = kokoro.create(phonemes, voice=req['voice'], speed=req['speed'], is_phonemes=True)
        if rate != 24000 or not 2400 <= samples.size <= 480000 or not np.isfinite(samples).all():
            raise ValueError("Invalid output")
        pcm = (samples.clip(-1, 1) * 32767).astype("<i2").tobytes()
        sys.stdout.buffer.write(struct.pack("<I", len(pcm)) + pcm)
        sys.stdout.buffer.flush()
        del req, line, phonemes, samples, pcm


if __name__ == "__main__":
    main()
