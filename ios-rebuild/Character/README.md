# Friday projection · asset and rendering record

The Build 68 renderer assembled a procedural head and separate primitives for body segments. See the pre-change FridayDisplay.swift and PresenceMesh.swift at e03f246. Build 69 replaces those surfaces and their joint controller. FridayPortrait still reads the existing preferences and the same LivingFriday session. No conversation store, account, provider or bundle ID change is required.

## Rights and build recipe

* [MPFB2 asset terms](https://github.com/makehumancommunity/mpfb2/blob/894957c40086d0751655c05fd75554014d186503/LICENSE.md) section C covers its bundled data under CC0 1.0. See LICENSE.md and LICENSE.ASSETS.md in this directory for the upstream terms. Only data is used from the distribution. The application does not link or copy the add-on code.
* [MakeHuman high-poly eyes](https://github.com/makehumancommunity/makehuman/tree/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/eyes/high-poly) carry CC0 data notices. inputs.sha256 records the exact download URL and SHA-256 of each source asset. No paid service, identifiable person's scan, remote model loader or new entitlement is involved.
* Run `python3 bake.py /path/to/cache` here with Python, NumPy, SciPy, Pillow and curl. Keep Python assertions enabled. Files are fetched only if missing. The app bundles both generated binaries and never runs the baker. Use the same dependency versions when comparing hashes.
* The selected adult proportions blend three MakeHuman base targets. The skin and black suit share underlying anatomical surface boundaries and bone influences. The garment is a surface treatment with no cloth dynamics. The eyes have separate geometry. The custom textures, hair cards, highlights, movement groups and packed data were created for Compass. The upstream community material catalog returned 403 here. High-detail pore, cornea, hairline, eyelash, mouth interior and wardrobe work remains. No external expense is required by this pipeline.

## Runtime

The mobile and studio packages use a common 74-joint layout with six hair groups, up to four normalized influences per vertex, texture coordinates, normals, 16-bit triangle indices and six facial targets. SceneKit consumes the weights and morphs directly. The camera, skinning, emitter and lighting share one scene per visible surface. A cache shares decoded geometry data. SwiftUI owns interaction, accessibility, captions and the compact Canvas fallback. The fallback also covers a failed asset load. Neither a humanoid stand-in nor a second assistant session is created. SceneKit is deprecated on newer Apple SDKs. A future RealityKit port requires validation of the same rig, shape targets and transparency. There is no measured comparative engine benchmark.

The renderer advances from elapsed time, interpolates gaze, expressions, pose, lighting, camera crop and compression, and uses speech measurements from the current playback path. There is no phoneme transcription. Directional guidance uses measured target rectangles. Arm direction remains approximate. Static mode, memory pressure, power limits and thermal constraints reduce rendering. A display callback is not evidence of a complete GPU frame.

## Review

Run Blender headlessly with `blender -b --factory-startup --python preview.py -- Studio face 0.19 /tmp/head.png` and repeat with `Studio full 0.12 /tmp/full.png`. These are independent rest-pose mesh previews with Blender lights. The native calibration captures use the actual simulator renderer. Neither demonstrates physical-device acceptance. Compare the hairline, eyelid contact, finger separation, fitted cuffs, color, motion, crop and expression under both engines before acceptance. The offline renders show smooth anatomy but conspicuous hair ribbons and simplified facial materials. Hyperrealism remains open.
