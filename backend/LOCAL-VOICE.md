# Optional Kokoro speech for Compass

The iPhone uses Apple's installed speech voices by default, with a preference for a feminine Irish English voice when available. A private Compass server can additionally synthesize short English answers using the free Kokoro 82M model and its British English Emma or Isabella voice. Both execute on the existing server CPU. No paid API, service signup or extra subscription is needed. Operating your own server still consumes CPU, memory, storage and network capacity.

## Configuration

Use an already authorized private deployment. On a hardened Linux host where temporary files may not be loaded as shared libraries, install the distribution’s espeak-ng package at /usr/bin/espeak-ng. The optional Docker image uses this path. The worker supplies plain text over stdin and accepts IPA phonemes without enabling markup or a shell. On a host without the executable, the Kokoro Python phonemizer requires support for loading its own temporary eSpeak NG library copy. Keep the normal Compass owner authentication and HTTPS proxy. Never publish the raw Node port, model directory, token or request bodies. Server activation and app consent are separate. No model files are distributed with the app or the source archive.

1. On a trusted Linux host, obtain [the int8 model](https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/kokoro-v1.0.int8.onnx) and [the matching voice bank](https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/voices-v1.0.bin). Place only the reviewed files in a directory outside the repository. Make the files readable by the service account, with writes restricted to the administrator. Check the digests below. The worker checks both again before loading.
2. For a direct Node installation use Python 3.11 or 3.12, Node 22.13 or newer and a CPU supported by ONNX Runtime. From the backend directory, after the usual npm install, run the following in a trusted shell. Replace the assets directory with its actual absolute path.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install --only-binary=:all: kokoro-onnx==0.5.0
export KOKORO_PYTHON="$PWD/.venv/bin/python"
export KOKORO_DIRECTORY=/path/to/reviewed-voice-assets
node check-neural-voice.mjs
```

3. The test launches an isolated authenticated loopback server, checks denial, then requires distinct nonempty 24 kHz PCM from both voices. It sends only a fixed test sentence and writes no audio. When ready on the private host, configure the server environment with the two absolute paths and ENABLE_KOKORO=true. Restart through the usual reviewed server maintenance process.
4. For Compose use the optional deploy/compose.voice.yml override with the regular compose.yml and an absolute COMPASS_VOICE_ASSETS variable. The override enables the optional Python build and a read-only model mount. Run `docker compose -f deploy/compose.yml -f deploy/compose.voice.yml config --quiet` to validate configuration before a separately authorized build. The normal server image omits the Python installation.
5. In Friday settings enable Adaptive Kokoro speech, confirm the displayed HTTPS origin, choose Emma or Isabella and press Preview Friday. Check Last playback. The toggle records permission, never server readiness. Use the same preview with the service unavailable to test Apple fallback. Check headphones before testing private playback.

SHA-256 digests of the two reviewed files

```text
6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb  kokoro-v1.0.int8.onnx
bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d  voices-v1.0.bin
```

The [Kokoro model](https://huggingface.co/hexgrad/Kokoro-82M) is published under Apache 2.0. [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx) is MIT licensed. The external Python environment includes phonemization and eSpeak NG dependencies with their own licensing. Check all upstream terms including the selected voice bank before redistributing assets or container images. No voices are cloned.

## Privacy and recovery

Only the fixed preview and short eligible answers from the authorized origin are sent to its authenticated POST /voice/local endpoint. Recalled passages, selected memory, workspace notes, free backup replies, local tools, agent speech and saved-message replay stay on Apple's path. Local-only and device-only mode, power or thermal pressure, unsupported characters, long text and absent consent also use Apple. An origin or account reset removes consent. Disable the toggle and stop playback to revoke the voice preference. No general internet TTS fallback is enabled.

One process renders one utterance at a time. The pipe accepts a bounded response, rejects silent or malformed audio and discards the worker on cancellation or timeout. The server returns 429 when occupied and 503 when unavailable. Private deployment proxies must forward Content-Length and leave binary audio unmodified. The client rejects redirects and excessive response sizes, cancels pending playback on interruption and waits 45 seconds before retrying after a service failure. Apple fallback may sound different and needs a supported installed voice. Test route changes, actual audio, interruption and meter timing on hardware. Meter amplitude and spectral changes do not establish phoneme or facial synchronization.

For rollback disable the app toggle and remove the override or server variables, then follow the normal service restart procedure. No database migration or account reset is needed. Use `node --test local-voice.test.mjs server.test.mjs` to retest service guards without an installed model.
