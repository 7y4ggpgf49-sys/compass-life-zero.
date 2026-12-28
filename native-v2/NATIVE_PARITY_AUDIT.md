# Native parity audit

Audit baseline: original `main` source tree and documentation, compared with `native-app-foundation`.
This is an implementation audit, not a release certification. A feature is **complete** only when the native behavior is implemented, migration/data handling is covered, automated tests pass, and the feature is verified on a supported iPhone. A screen or a static source check alone is not completion.

## Workspace-by-workspace comparison

| Workspace | Native implementation found | Remaining work before complete | Status |
|---|---|---|---|
| Planning | SwiftData tasks, goals, milestones, priorities, due dates, task dependencies with cycle prevention, recurring tasks and missed-occurrence recovery. Milestones support linked task verification and overdue/upcoming/complete states. EventKit calendar read/create/edit/delete with overlap and near-duplicate checks on create and edit. | Verify dependency edge cases, recurrence recovery and EventKit behavior in simulator. Implement cross-device calendar synchronization with stable external event IDs. Complete legacy migration verification. | Partial |
| Money | Local income/expense ledger, budgets, bills, recurring bill rules, category and six-month cash-flow reports, monthly budget pace forecasts, and reachable CSV import with bounded quoted-field parsing, normalized duplicate detection and regression tests. | Financial institution authorization/provider adapter and automatic bank sync are absent. Add account identity, provider cursors and changed/removed transaction reconciliation after selecting a supported provider. No payment or transfer support is claimed. | Partial |
| Health | Read-only HealthKit activity history, configurable step/exercise/protein targets, named custom metric goals, historical goal success analytics, manual meal and workout logs, and daily logged-total checks. | Validate query aggregation, permissions, empty/denied states and charts on a physical iPhone. Manual meal/workout logs are not independent verification of food intake or exercise performance. | Partial |
| Studio | Local text/Markdown editor, templates, folders, RTF import/export, basic DOCX/XLSX text and cell import/export through bounded Office Open XML packages, local Core Image filters/adjustments/rotation with PNG export, PDF text extraction/OCR, PDF page-note annotations and annotated-PDF export. DOCX headings and XLSX row/cell structure have round-trip unit tests. | Full Office formatting, formulas/styles and complex document fidelity; crop/advanced image workflows; PDF text editing, markup tools and large-file/device verification. | Partial |
| AI | Configurable HTTPS OpenAI-compatible primary and fallback endpoints with separate device-only Keychain keys, automatic one-time fallback after primary failure, explicit per-request approval, streaming, provider token usage, published model-list lookup and provider-reported capability metadata. | Validate multiple provider adapters and failure modes on device. Capability metadata is provider-dependent and does not replace live tests. Approved external tool execution and per-tool consent/audit remain absent. | Partial |
| Agents | Local mission drafts, approval queue, checklist execution, completion history and reviewable records. | Specialist execution, structured worker handoffs, dependency graph validation, bounded retries/resume and mission-level failure tests. | Partial |
| Memory | Device-only AES-GCM encrypted notes, Keychain key, Face ID/device-passcode gate, category, expiry metadata, edit history, lexical and local NaturalLanguage embedding-assisted retrieval. Explicit expiry cleanup added in commit `5ef2a22`. | Validate semantic ranking on-device and non-English fallback. Verify expiry cleanup and old encrypted note decoding. Complete migration from the original web vault or provide an explicit supported export/import path. Cloud recovery is not implemented for the device-only memory key. | Partial |
| Research | Public HTTPS source capture with bounded responses, redirect blocking, extracted text, source citations and evidence comparison. | Scholarly/indexed search provider, JavaScript-rendered page support, source quality review and live-device network-policy validation. | Partial |
| Voice | Foreground Speech recognition and speech synthesis, permission checks, command review before local save. | AVAudioSession route-change handling, Bluetooth input/output selection, interruption recovery, audio-engine restart and real-device tests. No always-on/background listening is claimed. | Partial |
| Automation | Local notification reminders with one-time and repeating schedules; recurring task and bill generation on view refresh. | Conditional triggers, workflow definitions, dependencies, retry/recovery, background execution limits and delivery-state tests. iOS background execution must remain best-effort and user-visible. | Partial |
| Communications | EventKit calendar operations, local email and SMS drafts with final approval in Apple system composers. | Mail provider OAuth/authentication, account refresh/revocation, calendar external-ID synchronization, conflict handling and communication provider integration. | Partial |
| Cloud & Sync | Encrypted local archive export/import with integrity checking; encrypted passphrase-protected backup and restore. | Native cloud backend adapter, encrypted remote snapshot upload/download, cross-device restore, revision conflict review and durable offline upload queue. Local backup is not cloud sync. | Partial |
| Security | Device authentication, Keychain isolation, bounded import/export, HTTPS host policy, redirect blocking, security center and static security checks. | Independent security review, DNS/IP pinning assessment, threat-model review, device-level data-protection validation and full regression suite. | Partial |

## Cross-workspace requirements

| Requirement | Evidence in native branch | Status |
|---|---|---|
| Workspace interfaces | Catalog contains 16 modules: AI, Planning, Money, Health, Studio, System, Chat, Agents, Tools, Memory, Research, Voice, Automation, Communications, Cloud and Security. | Interface catalog exists. Feature parity is not complete. |
| Accessibility and Dynamic Type | Some controls have labels/hints and standard SwiftUI layout. | Full VoiceOver, Dynamic Type, contrast, focus order and larger-text audit missing. |
| Localization | System locale is used in selected date/number displays. | String catalog, pluralization, RTL and locale test coverage missing. |
| Loading, error and empty states | Several workspaces have local status text and empty states. | Consistent reusable state model and exhaustive state coverage missing. |
| Privacy and haptics | Local-first storage, prompt approval, credential isolation, security center and shared haptics helper. | Audit every workspace for preference enforcement, sensitive previews, logging and data export. |
| Task and goal migration | Legacy importer recognizes task and goal records. | Validate representative real-world legacy fixtures, duplicate behavior and rollback. |
| Budget forecasts and reports | Local budget and cash-flow reporting exists. | Verify formulas, edge cases, CSV reconciliation and report exports. |
| HealthKit integration | HealthKit read adapter and permission center exist. | Capability, entitlements, data types and hardware behavior need verification. |
| Chat migration and attachments | Local chat records, attachment import/preview, bounded extraction and audio transcription. | Verify all legacy message variants and file formats on device. |
| AI streaming and usage | Streaming client and provider-reported usage display exist. | Test malformed SSE, cancellation, timeout, provider errors and usage omissions. |
| Agent approvals and history | Local approval queue and mission history exist. | Specialist handoffs, dependencies, retry and failure recovery missing. |
| Memory encryption and recovery | Native device-only encrypted vault with Keychain key and authentication. | Legacy vault migration, semantic retrieval quality, expiry tests and recovery story remain. |
| Research citations and evidence | Saved source URLs, excerpts, citation text and evidence comparison exist. | Scholarly discovery and JS-rendered pages missing. |
| Voice permissions and interruption recovery | Microphone and Speech permission handling exists. | Audio interruptions and Bluetooth recovery remain. |
| Contacts, email and SMS | Contacts read flow and Apple Mail/Messages composers exist. | Real account-provider auth and device workflow verification remain. |
| Apple Shortcuts | App Intent quick capture exists. | Validate phrase discovery, parameter coverage and installed-device behavior. |
| Encrypted backup and restore | Local archive integrity check and AES-GCM encrypted backup service exist. | Cross-device cloud sync and conflict handling remain. |
| Legacy migration and credential filtering | Legacy encrypted importer, bounded parsing and recursive credential filtering exist. | Complete fixture-based parity verification and unsupported-section review. |
| Security and network validation | Native validator, security audit and unit tests exist. | CI must pass and independent review/device tests remain. |

## Original-source areas used for this comparison

- `COMMAND-CENTER.md`, `COMPASS-3.0.md`, `COMPASS-4.0.md`, `COMPASS-5.0.md`
- `AGENT-PLATFORM.md`, `INTEGRATIONS.md`, `SECURITY-AND-NATIVE.md`, `RELEASE.md`
- Original modules: `core.js`, `command-center.js`, `agent.js`, `agent-platform.js`, `mission-studio.js`, `creative-studio.js`, `intelligence.js`, `intelligence-center.js`, `integrations.js`, `cloud-sync.js`
- Original native companions: `ios/` and `native/`
- Native migration target: `native-v2/`

## Verification gate

1. Generate the Xcode project with XcodeGen.
2. Run `python3 native-v2/validate_native.py`.
3. Run `python3 native-v2/security_audit.py`.
4. Run `xcodebuild test` on the configured iOS Simulator.
5. Build the generic iOS Simulator target.
6. Install on a supported iPhone and verify permissions, persistence, file import/export, HealthKit, EventKit, audio routes, notifications and migration.
7. Mark a row complete only after its acceptance tests and device checks pass.

The current native workflow is configured to run these release gates on pushes and pull requests. Until a successful run and device verification exist, the branch must not be described as fully complete or ready for distribution.
