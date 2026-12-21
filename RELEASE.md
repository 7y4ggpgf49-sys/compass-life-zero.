# Compass web 64 and companion 1.5

[Open Compass](https://7y4ggpgf49-sys.github.io/compass-life-zero./) · [Simulator build](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/50927371866) · [iPhone setup](ios/README.md)

## Install and use

Open the original link in Safari. Use Share → Add to Home Screen for standalone use. Keep your existing browser and vault until you verify access in the new context. The same domain and vault format are preserved. If you see a new vault prompt unexpectedly, stop and check the browser profile, original address and backups.

- Home → Customize home hides or restores any of five sections. The choice stays on this device. Find a section filters headings on long screens.
- Money → Net worth and reserves or Studio → Intelligence → Money records a dated balance sheet. Enter total cash including reserves. The chart shows progress toward a savings target. Cash flow compares consecutive 7 and 30 day periods using recorded entries. Missing entries distort the result. These snapshots never initiate transactions.
- Settings → Cloud workflows lets you choose the next run, priority and recurrence. Local clock uses the browser timezone and shares its name with Supabase. Fixed intervals preserve the previous behavior. Refresh queue, set every desired scheduling field and select Apply schedule on the intended job. A stale edit requires a refresh. The server checks every five minutes in batches of 100. Missed intervals coalesce. The inbox receives a trigger. Private reports need an unlocked app. Avoid daylight saving transition hours for precise schedules.
- Voice uses the device or optional Kokoro. Initial neural loading requires internet, model files and working WebAssembly. If speech fails select the device engine, allow microphone access, check output routing and retry while visible. Hardware and browser support vary.

## Recovery

1. Keep the local passphrase and cloud recovery key separately offline. A cloud account password alone cannot decrypt a snapshot.
2. Export an encrypted local backup before changing devices. In Settings → Compass Cloud sign in and review the remote revision. For the first upload generate and securely store a recovery key. Keep the same key for future uploads.
3. Open Encrypted backup history → Load slots. Save the current remote revision to an empty slot before uploading changes. Slots never rotate automatically. Each holds one encrypted copy. Delete copy removes only the chosen slot.
4. Restore locally validates the encrypted copy and asks before replacing local state. The current encrypted vault becomes the local checkpoint, replacing the prior checkpoint. Automatic upload pauses. Inspect records before reviewing the remote revision again. Use Vault safeguards for local checkpoint controls.
5. On connection loss keep the tab and browser storage intact. After a write timeout review remote state before retrying. For a stale release save drafts, close other Compass tabs, check updates online and reopen. Never clear site data as an update step.

## Deployment and cost

Use the existing GitHub Actions Pages workflow. Public assets pass through an allowlist and shell fingerprint check. Run Node 22.13+ with npm ci in backend, then npm run check and npm test. At repository root run node tests/browser-check.mjs, node --test tests/device-connection.test.mjs and node tests/release.mjs. See backend/.env.example for private host configuration. Keep secrets outside Git. Never place server credentials in Pages. Apply the ordered Supabase migrations only to a fresh project with Auth and pg_cron. The existing project already has all five. Do not replay them.

Estimated incremental recurring fee is $0 while using existing free allowances and local processing. No paid services enabled. The database measured 11 MB during review. Five-minute scheduling means 288 runs per day. Three optional checkpoint slots add up to 24 MB of ciphertext per account at the database limit. The current browser enforces a smaller 2 million character limit per snapshot. Initial voice weights are about 92 MB plus runtime and voice data. Full billing and bandwidth totals were unavailable. Monitor provider dashboards before scaling.

## Evidence and completion checklist

The following entries describe tested subsets. Open items include unimplemented work and behavior without end-to-end verification. No category has blanket production certification.

| Area | Evidence | Open |
|---|---|---|
| 1 Infrastructure | Fingerprinted shell, staged update script, pinned backend lock, offline browser reload | Long-run battery and memory profiling, PDF dependency integrity verification |
| 2 AI | Backend routing, fallback and private gateway tests | Live provider quality, model switching with real accounts, accuracy evaluation |
| 3 Research | Source filtering, PDF worker, reviewed evidence, mock model | Live multi-source claim validation, current news and media providers |
| 4 Voice | Chromium generated and played 2 seconds with real q8 model and local fixtures | iPhone downloads, Bluetooth, interruptions, original custom voice |
| 5 Memory | Encrypted offline recall, corrections and duplicate detection | Cross-device user session and semantic model quality |
| 6 Jobs | SQL rollback tests for recurrence, priority, delivery and next occurrence. Browser edit with mock transport | Closed-app private computation, push and full background research |
| 7 Money | Balance history, reserve calculation, cents and date tests, browser restore | Bank authorization, live credit provider and actual account reconciliation |
| 8 Productivity | Task, focus block and conflict regressions | End-to-end external rescheduling and workload evaluation |
| 9 Wellness | Local logs and companion build | HealthKit permissions, long-term tracking and planning validation |
| 10 Coaching | Goal checkpoints, review and local suggestions | Longitudinal behavioral and opportunity cost models |
| 11 Communications | Calendar parser, local planner, native export compiles | OAuth, live sending, calendar round trip and location delivery |
| 12 Creative | Shot checklist, quote calculations, PDF extraction and creative drafts | Full invoicing, document formats and live vision evaluation |
| 13 Coding | Existing project tools and repository CI | End-user GitHub write approval, editor and execution sandbox |
| 14 Cloud | Five migrations, four owner-scoped tables, encrypted checkpoint recovery with mock network | Real account recovery, offline cross-device synchronization and merge |
| 15 iOS | Unsigned simulator build and archive succeeded | Device signing, APNs, HealthKit, widgets on hardware, Live Activities and CarPlay eligibility |
| 16 UI | Mobile viewport regression, section filter and persistent widget controls | VoiceOver audit and graphics profiling on iPhone |
| 17 Security | See findings below | Full independent audit, account lifecycle and provider permission review |
| 18 Reliability | Backend failure tests, offline and update guard | Extended outage, cache transition and load testing |
| 19 Tests | 51 backend tests, 8 device tests, 315 browser-script PASS lines, separate real Chromium and SQL checks | Hardware, production accounts and external credentials |
| 20 Release | Main branch Actions builds and deployment checks. Verify final fingerprint against deployed footer | Phone distribution and provider-specific acceptance |

## Security review and test boundaries

Supabase security advisor reported zero findings. Backend and locked voice-build npm audits reported zero known vulnerabilities. Four high-severity findings in the original voice build dependency tree were cleared by pinning sharp and tar in the browser-only build. The workflow disables install scripts. Owner tests used temporary identities within transactions rolled back after checks. The checks covered checkpoint reads and deletes and queue edits across owners. Database policies scope snapshots and inbox by owner. Queue edits are limited to time, recurrence, zone and priority. No customer vault was opened. Database tests do not establish live authentication or token renewal.

The web vault uses browser storage on a shared GitHub Pages origin. Other code on this origin is a trust boundary. Keep unrelated apps off the origin. Use a dedicated hostname after planning encrypted data migration. Cloud sessions stay in memory. Backup ciphertext is encrypted locally, while schedule metadata is visible to the server. Calendar and Health JSON exports are plaintext. Remove them after import. Review external actions and never enter bank passwords into Compass.

Tests in tests/recovery-smoke.py use Playwright with local synthetic data and mock cloud transport. Serve the staged site on loopback port 8898 and pass the Chromium binary path. tests/voice-smoke.py also needs local copies of config.json, tokenizer.json, tokenizer_config.json, model_quantized.onnx and bf_emma.bin from onnx-community/Kokoro-82M-v1.0-ONNX in a temporary fixture directory under the staged root. Never publish test fixtures. The SQL checks in tests use rollback and require an isolated administrative test session.

### Neural voice recovery

The default for an unset voice engine is device speech. An explicit saved engine selection takes precedence. Use Friday Human Voice Studio to test Kokoro without changing the saved preference. The first neural session downloads the runtime on demand. A failed library import retries at a fresh URL. Only allowlisted public voice runtime assets enter the shell cache. The model library manages its own weight cache separately. Browser storage pressure or an updated shell may require a new online session.

On Chromium the live online model generated and played a two-second sample before this fix. An offline-first reload reproduced a rejected module import. The updated staged browser test deliberately fails the first offline request, reconnects to real model files served locally, plays the sample and repeats after an offline reload. Both playbacks completed.

### Upgrade and deployment evidence

A synthetic encrypted task created in the original v62 service worker environment remained readable after moving to the fingerprinted v64 shell and unlocking offline. The 19c95dd build passed public mobile-width startup, offline reload and online neural playback with the live model. The browser test permitted the execution environment's TLS proxy. Separate HTTPS downloads used certificate verification. The follow-up voice lock makes the build reproducible and adds voice runtime content to the release fingerprint.
