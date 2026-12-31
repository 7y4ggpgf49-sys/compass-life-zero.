# Compass Personal 1.6 · Build 74 development checkpoint

**Release decision: hold.** The original tracker has 330 open requirement groups and 0 fully verified groups. Build 74 has no physical sign-off. The 93 phase records, 26 reconstruction phases and earlier amendments remain. The latest 32 directive sections carry 467 overlapping items, including the individual duties of all 30 agents. They are traced separately without changing the original denominator. See master.json for requirement-level dependencies, evidence and remaining work.

## Source and recovery

* Branch `compass-1-6-native`. Baseline Build 72 source `8e74db4`, tracker snapshot `c23a9c2`. [Previous package](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52898863502/artifacts/18303920110).
* `a88acc9` introduced energy rendering, travel, conversation repairs and expanded tracking. Mac capacity prevented a dedicated Build 73 result. Build 74 includes those changes.
* `de378ad` updated free-provider routing and scheduled backend operations. `200c04f09b54373f223455f609673e6f6400daa3` is the tested Build 74 source. See files74.txt for the file delta.
* [Personal package](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52997403515/artifacts/18344371314) · [Windows bundle](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52997403515/artifacts/18344371305) · [Native run](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52997411596) · [Regression run](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52997411652).
* GitHub Actions compiled arm64, checked bundle metadata, archive integrity and SHA-256, then uploaded the unsigned 22,862,027-byte IPA. GitHub reports expiry January 14, 2027 at 16:23 UTC. The download host returned Forbidden to this environment for both packages. GitHub access and local signing are required. No Codemagic token was available. See DEVICE74.md for checksum, installation and rollback.

## Changes and evidence

| Problem | Finding and response | Evidence and remaining work |
|---|---|---|
| Unmotivated sliding | Timer-driven roaming and spring steering replaced with geometry-driven planning, swept clearance checks, compression, transport and restoration. A blocked route can leave the companion stationary. | FlightTest checks simulated 30, 60 and 120 Hz. Record real controls, dense layouts, keyboard, VoiceOver and motion on device. |
| Rejected visual | Shipping views use one temporary energy renderer. The previous figure requires explicit simulator calibration flags. | No cinematic character sign-off. Energy movement does not prove skeletal movement. |
| Missing conversation turns | Playback interruption could skip the completed response checkpoint. The index rejected very long conversations. Updated save ordering, consent invalidation, search and history validation. | Swift tests include 4,097 Unicode turns, consent changes, legacy metadata and interrupted recall. Confirm production termination, migration and authorized model retrieval. |
| Specialist authority | Copies could rely on static catalog limits and lose their immediate source. New copies retain the source. Execution checks the entire recorded chain, shares wake limits and invalidates dependent approvals after edits. | MissionPolicyTest covers disabled ancestors, cycles, restart, shared limits and cancelled dependencies. Previously flattened ancestry cannot be reconstructed from absent IDs. Inspect existing copies. |
| Blocked queues | Queued jobs could wait on cancelled prerequisites or miss deadlines during dependency waits. Added deadline wakes and reconciliation at changes, restart and execution. | Local tests verify idempotent blocking. Check real wake scheduling and editing after expiry. |
| Server stalls and retries | A local provider could consume the whole request window. Updated deadlines, cancellation propagation, provider cooldowns, rate handling, stale leases and scheduled retry identity. | Isolated server tests include process restart, duplicate requests, malformed responses and cancellation. No live deployment or new service authority. |
| Verification | Added guided checks for interrupted replies, energy restoration, revoked parent access and cancelled prerequisites. Marked character prerequisites in the instructions. | 6 inventory tests and 8 tracker tests passed. 7,270 registry items and 21,810 isolated result rows exercised storage and invalidation. Fixture verdicts are excluded from actual user outcomes. |

Backend syntax checks and 112 tests passed with zero failures. CI also recorded 8 connection tests, 157 encrypted command-path checks and 47 explicitly simulated checks. The portable Swift regression suite passed, including 1,000 synthetic two-step missions. See portable74.txt. A Linux wall-clock test passed at 30 seconds and 2, 5, 15 and 30 minutes. It processed 106,647 iterations, 223 transfer requests and 121 asset decodes with a maximum loop interval of 109.33 ms. This is CPU-side synthetic logic with no microphone, display or GPU. It provides no phone frame rate, battery, latency or thermal result.

## Character assets and acceptance

The repository records CC0 MPFB2 data and MakeHuman eye geometry with source hashes in ios-rebuild/Character. The existing garment uses surface treatment. The available rig and morph targets do not produce the requested human appearance, foot contact or convincing dialogue. No new licenses or purchases. A reviewed original or redistributable character still needs detailed skin and eyes, brows and lashes, natural hands, fitted black garment geometry, integrated luminous hair, mobile levels of detail, facial and speech shapes, contact-aware locomotion, seated and gestural clips. Asset authoring, retargeting, expression blending, motion capture review and final shader work remain open. Preserve the energy fallback until visual and hardware acceptance.

## Unresolved execution

All 30 agents still require role-by-role operational verification. Local readbacks and provider text cannot establish independent evidence. Full specialist workflows, cross-device and remote execution, detailed identity, collaboration, agent learning, guidance to every control, universal form population, workspace workflows, offline synchronization, conflict recovery, prediction and life simulation remain incomplete. See the individual agent, connections, extension and task records. Unfinished implementation remains development work.

Live verification requires an authorized server deployment and provider configuration, account-specific Google and Microsoft OAuth registration and consent where implemented, authorized financial provider access and eligibility for Chime, and iOS permission grants for relevant native services. Do not provide banking passwords to Compass. Apple Notes remains limited to supported sharing and import paths. Full Watch, health and widget testing requires the corresponding capabilities, team, identifiers, device pairing and provisioning. No new paid service, production deployment or destructive migration was performed.

## Apple simulator evidence

All three native jobs passed. The clean iOS app, widget and Watch companion compiled, the unsigned device configuration compiled and the simulator launch check passed. 20 Personal UI cases passed with zero failures in 614.628 seconds. The encrypted recovery and local workflow fixture passed in all three settings. [Simulator captures and recording](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52997411596/artifacts/18345712589). Two 540-pixel calibration crops in projection-images show a luminous center and curved gold filaments. Neither shows a human. Pixel change with activity measured 16.15 mean RGB units and 0 on restoration. Video inspection and hardware acceptance remain open.

| Build 74 simulator exercise | Mean callback Hz | Maximum gap in seconds |
|---|---:|---:|
| Mixed energy | 23.50 | 1.724 |
| Mixed economy | 23.82 | 1.465 |
| Mixed still | 13.91 | 3.337 |
| Isolated portrait draw | 52.38 | 1.180 |
| Isolated full draw | 57.21 | 0.150 |

See apple74.json. The longest mixed gap arrived during pinned dialogue in all modes. The prior 4.578 s peak did not recur in this sample. Significant stalls persist even with motion off. The callback stage can include work that began earlier. The still gap exceeded the measured pin interval itself. This is evidence for further profiling, not a causal diagnosis. Build 74 logged the clearance observation only to simulator stdout, so the workflow pass does not establish actual target clearance.
