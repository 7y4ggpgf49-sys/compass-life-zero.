# Compass 1.6 · Build 72 · Friday projection review

**Development build. Visual and physical acceptance remain open.** The baseline was Build 68. The tested source is [8e74db4](https://github.com/7y4ggpgf49-sys/compass-life-zero./commit/8e74db41d1e898e321d93c460c2fb0fd19d913ac) on compass-1-6-native. No production account or personal record was used.

[Unsigned Personal IPA](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898863502/artifacts/18303920110) · [Windows bundle with instructions](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898863502/artifacts/18303895276) · [Simulator images and motion recording](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898871716/artifacts/18304710464) · [Build 71 rollback](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52893296005/artifacts/18300008129)

The 22,858,337-byte IPA expires January 14, 2027 at 04:18 UTC according to GitHub. Sign in with repository access. SHA-256 is `b71c738311e135655875ead87bb9ad876fbe37ff506aa9764887315687b154f2`. [Packaging CI](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898863502) checked arm64, resources against both input binaries, bundle, permission descriptions, ZIP integrity and checksum. Both attempts to independently fetch the IPA and simulator archive received Forbidden. The linked recording was captured in CI but has not been manually reviewed. No Codemagic result was verified.

Use the existing compatible personal signer and provisioning, bundle identity, team and Keychain access. Back up before updating. Do not delete the prior installation. The Personal IPA excludes Watch and widgets. Installing those requires a separately signed full configuration, matching provisioning profiles and the appropriate entitlements. No changes to production records, model schema, AI services, billing or signing were required.

## What changed

* 8503c28 removed disconnected primitive geometry. Two locally bundled MakeHuman-derived character levels share a 74-joint layout, fitted dark surface, separate eyes and six facial shapes. Projection data loads away from the UI thread. SceneKit drives skinning, facial blending and rendering. SwiftUI retains the companion and conversation controls. The emergency fallback is energy only. No second assistant, paid service or new account requirement was introduced.
* ade20a6 and 47c6072 added local fullscreen presentations, targeted guidance, movement based on velocity and a suspended waiting pose. Open fullscreen presence and choose **Present**. Select one chart series, date, calendar day, priorities, goals, saved research or missions. Data stays local to this presentation. A user who has not granted full Calendar permission sees instructions. Navigation controls and individual record access still depend on the existing app. The presenter follows the panel geometry. It does not solve inverse kinematics to each chart point.
* 87e3460 fixed a Swift catch binding that shadowed the view error flag. Builds 69 and 70 exposed incorrect scalp and eye placement on the simulator. Replacing the additive treatment of absolute shape positions with normalized weights in 71592be corrected alignment. The restoration test now compares central RGB samples, rejects blank captures and requires a visible change and a close return. The old byte-for-byte PNG comparison failed on both earlier builds.
* 8e74db4 added a conforming hair base, softened the emitting particles, moved their origin away from the face and added independent SceneKit draw timing. Asset generation and CC0 source notices are in ios-rebuild/Character. No third-party application code was imported. The mobile asset has 33,440 triangles, the studio level 139,782. All 88 mobile and 184 studio shared boundary points retain their bindings through all six shapes.

## Native visual review

![Initial regression](projection-images/Portrait69.jpg)
![After morph correction](projection-images/Portrait71.jpg)
![Current native portrait](projection-images/Portrait72.jpg)
![Current native body](projection-images/Full72.jpg)

These are center crops from an isolated iPhone 16 Pro Max simulator capture. Crop sizes differ between runs. The latest frames show eyes, attached hands, dark fitted clothing and a covered scalp. The hairline remains sharply defined, highlights and skin look synthetic, and the hand pose needs animation review. The current result is a stylized skinned figure. It fails the requested hyperrealistic standard. Offline Blender images use different lights and are included separately in the evidence bundle.

## Measurements and evidence

[Native CI](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898871716) passed all 20 UI cases in 840.413 seconds, both isolated recovery paths and the full configuration build checks including Watch and widget. The central image mean change was 3.583 RGB units and returned to 0.0. The metric-selection test read an isolated water value then verified the expense view cleared it. See apple72.json for case names, timings and raw cadence results.

| Simulator workload | Mean callbacks/s | Largest gap |
|---|---:|---:|
| Isolated portrait, SceneKit | 56.29 | 328 ms |
| Isolated full body, SceneKit | 59.66 | 101 ms |
| Isolated display link, both views | 60.00 | 17 ms |
| Navigation, local commands and dialogue, display link | 4.93 | 4.58 s |
| Same combined test in Economy | 9.31 | 1.93 s |

These runs do not establish sustained GPU frames, CPU consumption, battery use, memory behavior or physical touch latency. The combined gaps remain a release concern. The backup round trip occurs after the timed interval. The evidence does not isolate the cause of the stalls.

[Regression CI](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898871727) passed 89 backend and 8 device-session tests, 157 encrypted command-path checks, 47 browser simulations and the dependency and container checks. The portable suite passed, including 21,735 isolated verification records across three round trips for 7,245 entries. Registry persistence is separate from testing those entries. Six inventory tests and five tracker tests passed. The continuous Linux logic soak passed 30, 120, 300, 900 and 1,800 seconds, completing 106,741 iterations and 121 asset decodes with a maximum loop gap of 127 ms. No sound input or GPU was exercised during that soak.

## Remaining work

All 26 H entries remain partial with physical verification pending. See projection69.json, now updated through Build 72, and master.json. The larger 93-phase plan retains 330 open requirement groups. The supplemental guided and advanced tracks remain open. This build does not establish overall application completion.

Character work includes natural hair roots, eyelashes, oral cavity, skin detail, cloth drape, gesture precision, authored motion, foot contact, hair collisions, optical refraction and true mesh-to-particle transformations. Current speech reaction uses playback levels and spectral brightness. Phoneme timing is unverified and manual Bluetooth, interruption and expression review remains necessary. The existing free assets are usable. Higher-fidelity authored assets and animation work remain outstanding. No purchase was made. Remaining coding is not classified as a credential blocker.

Use DEVICE72.md for guided tests. Capture the stall during a release-mode physical run with Instruments, check motion and light transitions in the recording, then repeat on the signed iPhone with a test account. A paired Watch is needed to assess Watch behavior. Live services require their own authorized accounts. files72.txt lists changes from the baseline, portable72.txt records the local checks and CHECKPOINT.md preserves the next actions.
