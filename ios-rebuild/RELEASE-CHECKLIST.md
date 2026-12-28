# Compass 1.1 (2) personal release candidate

[Draft PR 12](https://github.com/7y4ggpgf49-sys/compass-life-zero./pull/12) starts from main 5e0bf76. See [installation, rollback and device acceptance](README.md). This is a partial native recovery. See [web feature inventory](NATIVE-PARITY.md) for subsequent additions awaiting the consolidated test. Keep the old app, web vault and signing identity until acceptance. No production deployment, schema migration, purchase or bank authorization was performed.

## Audit and release notes

The personal package builds ios-rebuild/Sources. The older ios companion and Pages deployment use separate targets. The repository had 11 remote branch tips. Two outside main include older Watch target experiments and a web finance branch. This change preserves the current SwiftUI implementation and existing data. SwiftData now adds optional DailyRecord.sourceID plus TaskPlan, DailyHabit and CompassBill models. Validate an in-place upgrade against a disposable copy. No server migration was added. The browser release tests exercise prior web functionality, including encrypted memory, queue retries, Office files and financial calculations. They cannot establish native parity. The 15 readiness workstreams in release-readiness.js are diagnostics, not proof of a canonical list of 15 screens or 55 additional tools.

The previous assistant initialized local-only mode on every launch. Its parser had no tomorrow agenda intent. Voice used a fixed capture window. These code paths were replaced. The original on-device audio failure still needs reproduction. An Apple voice may vary with installed assets. Unsupported expression and variation parameters are omitted.

| Capability | Status | Evidence or remaining acceptance |
|---|---|---|
| Backend and web regressions | Implemented and verified | Node 24, locked install, process startup, authenticated HTTP, offline shell and device storage tests |
| Daily agenda and command recognition | Implemented and verified | Swift intent checks including tomorrow and a 23-hour DST date |
| Calendar, tasks and reminders | Implemented but requires physical-device validation | EventKit day/week reads, local overdue tasks, Apple editor, reminders list/create/complete, timed task edits and filters |
| Voice endpoint logic | Implemented and verified | Swift speech level, pause, silence and timeout tests |
| Audio and Friday | Implemented but requires physical-device validation | Partial text, waveform, offline mode, opt-in online speech, hands-free cycle, stop/sleep and interruption handling. Resume manually after route changes |
| AI | Implemented but requires external authorization | Connected default, bounded session history, local override, two supported Groq models, opt-in free fallback excluding private memory. Deploy updated backend before discovery |
| Profile and memory | Implemented but requires physical-device validation | Skippable prompts, local name, search, edit, delete, duplicate guards and offline recall. Interview is rule-based |
| Research and agents | Implemented but requires external authorization | Public analysis, provider consent, recent report and citations saved to Studio, existing recurring research and retry queue |
| Finance arithmetic | Implemented and verified | Signed cents, malformed CSV rejection, month boundaries and spending limits tested |
| Finance UI | Implemented but requires physical-device validation | Daily log CSV preview, exact-match filtering, local monthly limit, six-month trends. Normalize exports to Date,Description,Amount. Manually add legitimate identical purchases |
| Banking | Implemented but requires external authorization | Independent refresh errors and explicit linked-account sync. No confirmed Chime connection |
| Health and Watch | Implemented but requires physical-device validation | Full build only. Read-only quantities, sleep interval union, workouts, offline summary context and receipt. Missing data stays unavailable |
| Studio | Implemented and verified | Plain text and multipage PDF generation tests. Draft editing, OCR and Files picker still require device checks |
| Mail and SMS | Implemented but requires physical-device validation | Editable templates, explicit Apple composer confirmation. Mail reading requires authorized account |
| Appearance and privacy | Implemented but requires physical-device validation | Reactive gold Canvas, motion and energy preferences, inactive privacy overlay, Keychain update and redirect rejection |
| Live production services | Blocked | Railway health request denied by cloud network proxy (403). No live account or database validation |
| Complete native parity | Not implemented | See remaining engineering list |

## Verification and remaining engineering

- [x] Run backend npm ci --ignore-scripts, npm run check, npm test (53 passed), npm audit (zero reported vulnerabilities). Isolated server smoke uses temporary credentials and does not exercise production.
- [x] Run node tests/browser-check.mjs (319 PASS lines including simulations), node --test tests/device-connection.test.mjs (8 passed), node tests/release.mjs and git diff --check.
- [x] Run Swift command, budget, ledger, voice endpoint, macOS Studio and backup import checks in Actions on 2a77122.
- [ ] Verify final simulator and personal workflows and record artifact integrity.
- [ ] Test real iPhone, paired Watch, Bluetooth, interruption, offline and accessibility flows in the README. Measure startup, energy and peak memory. Test recovery using disposable accounts before live data.
- [ ] Verify production provider credentials, free-tier limits, Railway health, Supabase Auth/RLS/sync conflict handling and migrations against staging. Keep OWNER_TOKEN, STATE_KEY_HEX, GROQ_API_KEY, optional OPENROUTER_API_KEY and bank/mail credentials server-side except for the owner's device Keychain token. Never replay migrations against production.
- [ ] Add cancellable streaming, automatic private conversation history with opt-in retention, specialist tool handoffs, model-driven onboarding, semantic retrieval and explicit per-memory expiry and sharing policies.
- [ ] Implement sync deletion markers and durable offline mutation queues, conflict review, account lifecycle, local recovery and native coverage for remaining web backup types. Deletion can currently be reversed by sync.
- [ ] Complete scheduling optimization, location triggers, Siri shortcuts, Watch voice/tasks/complications and advanced wellness history. Preserve foreground microphone consent.
- [ ] Add research folders, independent claim validation, robust reconciliation and provider-specific CSV adapters. Verify Office round trips and extend advanced formatting and worksheet support.
- [ ] Reconcile every historic tool and workspace against the intended catalogue. Complete navigation, permission, accessibility, security and device performance review before promoting the candidate.

Use git diff --name-only 5e0bf76...HEAD for the complete changed-file manifest. The review branch contains the implementation, tests, workflow changes and documentation. No server database files changed.

## Deferred validation

The early 2a77122 simulator job failed during the combined launch step. On 09fe1fb the full build compiled for simulator, widget, Watch and unsigned device. A fresh simulator booted but installation failed with IXErrorDomain code 2 while creating the CompassWidget.appex placeholder. The new specification supplies explicit widget bundle metadata and matching version numbers with a packaged-plist check. Recheck installation and launch on the next full run. The personal build excludes this extension. Superseded personal runs were cancelled. No new IPA is certified. Run all checks on the final source before device acceptance. The additions listed in NATIVE-PARITY.md after 09fe1fb include uncompiled code.
