# Compass 84 development review

Resume from evidence commit 527e49e on compass-1-6-native. Native source 4d4b9c96d529fd118906fbf546f096c7d9ed609c. Server and association review de9a85f86ae9d2ee8c7cb37e2d6f1ce3e9f28b85. No IPA was requested or packaged in this cycle. The Build 83 IPA remains a different revision and cannot establish Build 84 behavior.

## Performance investigation

In [the Build 83 sampling run](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/53057002032) the clean original app took 1,145 ms to the first display tick for both Life and Friday. Returns measured 333 and 448 ms. The two main-thread samples in the retained stack both show SwiftUI layout and navigation bar preparation, including UIHostingController.promoteTitle, GraphHost.flushTransactions, DynamicLayoutViewChildGeometry and LayoutEngineBox.sizeThatFits. Two samples cannot identify the distribution of time or attribute the original 4.58-second interruption. There was no evidence to identify an external AI request as the cause.

I removed redundant global tab-state publications. Open, back, origin, area, expanded, menu, direct, keyboard reply, visibility and wake signals now use per-property observation. Opening the tab avoids clearing an already empty panel. The isolated observation test verifies that an open request leaves location subscribers alone. Mixed runs record CPU for the whole process, wall elapsed to callback entry, and evaluation counts for the assistant, access modifier, tabs, Life and Friday content. Display tick remains the first display timestamp at or after destination appearance. Counts are diagnostic only. Neither process CPU nor the callback frequency is physical GPU throughput.

## Independent regression scope repair

VerificationLedger.install repeatedly scanned the entire catalog once per hop through a reverse-ordered chain. It now traverses an index of dependents. Scope tests cover a 4,096-node chain, cycles, an unchanged control, removal, reinstallation and decoding. A separate Linux Swift benchmark built both algorithms with -O and took the median of three runs per input. For 2,048 synthetic items the old algorithm took 661.37 ms and the new algorithm 2.30 ms. See scope84.txt and scope_benchmark.swift. This operation runs in a detached task during catalog loading. It cannot explain the tab timing on its own.

## Voice, privacy and operating requirements

Kokoro is opt-in on an authorized private Compass server. Apple remains the default and fallback, preferring an installed feminine Irish voice where available. The two optional voices use British English. The server checks model digests, authenticates the caller, permits one bounded worker, cancels disconnected requests and releases an idle model. The client binds consent to the server and excludes local-only and memory-enriched requests. See LOCAL-VOICE.md. No public deployment, live account change or paid provider was used.

The 135 backend tests passed. A separate authenticated CPU loopback generated 3.008 seconds of mono PCM with Emma and 3.072 seconds with Isabella. Cold and warm latency differ, so these samples do not rank the voices. The external Docker dependency download failed DNS resolution. A cached dependency build passed isolated loopback with a read-only filesystem and no network. The package installation path still needs an online build in its deployment environment. iPhone playback quality, microphone behavior, interruption timing, audio routing and headset transitions remain unverified.

## Universal Links

The native receiver stages exact HTTPS destinations in memory for confirmation by the unlocked tab host. No free-form content or command parameters are accepted. The portable tests exercised nine destinations. Seven Python association tests covered generated entitlements, website scope, direct HTTP behavior, signature fields, applications without the capability and profile constraints. The HTTPS and signed metadata fixtures do not verify a real website or signing profile. Follow UNIVERSAL-LINKS.md for origin, Apple CDN, codesign, embedded profile and device acceptance. The Personal path remains separate.

## Scope

The master indexes all 330 original groups under the original 93 phases. It links the 53-phase consolidated directive, 14 Friday corrections and prior supplemental scope separately. A related source path is a review lead only. Direct automated closure is recorded for 20.3 inventory drift, 20.4 dynamic count, 32.2 revision and dependency comparison, and 78.3 prevention of AI advice being accepted as tool evidence. None of these results closes an entire phase. The remaining 326 groups lack full implementation sign-off. All 330 await final acceptance. No physical records were submitted.

## Completed Apple runs

GitHub native run 53069759172 succeeded with 22 UI passes, no skips and no failures. Regression run 53069759188 passed. The independent mixed display timing gate failed all 12 selections. The longest callback interval was 1.467 s and the largest recorded main actor wake delay was 1.180 s. The isolated optimized build in run 53070182328 missed 11 of 12. Its one sub-300 ms display timestamp was 293 ms with a callback observed at 305 ms wall time. This diagnostic did not repeat the 22 UI cases. See navigation84.csv and optimized84.csv.
