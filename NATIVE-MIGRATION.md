# Compass native app migration

## Goal
Replace the current WKWebView-first iPhone experience with a real SwiftUI app while preserving every existing web capability until a native equivalent has passed feature-parity and data-safety tests. The current web app remains the reference implementation and fallback during migration.

## Repository audit
- The active iPhone installer workflow builds `ios/CompassCompanion.swift`.
- That target embeds the remote Compass website in WKWebView. The companion also has native calendar, location, notification, local voice and PDF features.
- `native/` is an older alternative project and is not included in the active iPhone installer workflow.
- Existing web modules include AI, planning, money, health, studio, system, chat, agents, tools, memory, research, voice, automation, communications, cloud sync and security.
- The active web application and current iPhone app are preserved. Native v2 is developed independently under `native-v2/`.

## Native v2 foundation
- SwiftUI app entry point and navigation.
- Native workspace catalog for the major Compass modules.
- Searchable native workspace grid and per-module migration scope.
- Clear per-module status so scaffolding is never represented as a completed feature.
- iOS Simulator build workflow on the migration branch.
- No vault contents, provider credentials or personal data are copied into the scaffold.

## Offline-first implementation added
- Added a SwiftData model for records stored locally by workspace.
- Connected the native SwiftUI app to a local model container.
- Added create, list and delete flows for local workspace records.
- Added completion toggles for Planning and Automation entries.
- Added optional numeric amounts for Money entries.
- Added explicit offline states for AI, Voice and Cloud & Sync. No provider call or cloud sync is attempted by the offline shell.
- Migrated a device-only encrypted Memory notes vault using AES-GCM, a Keychain-held key and LocalAuthentication. This vault is separate from the old web vault and does not claim compatibility with its encrypted data.
- Added a read-only Apple Health dashboard for seven days of steps, active energy and exercise minutes. Permission is requested only when the user opens the dashboard and taps the access action.
- Added PDFKit text extraction with local Vision OCR fallback for scanned PDFs, bounded to 20 OCR pages, 15 MB input and 120,000 output characters.
- Added a native Studio text/Markdown editor with UTF-8 text import, local project storage, character/size limits and TXT export.
- Added a native task and goal planner with due dates, priority labels and completion tracking.
- Added a legacy encrypted web-vault importer for the existing AES-GCM/PBKDF2 export envelope. It decrypts locally with the old passphrase and migrates supported tasks, goals, bills, logs, chat messages and settings. Provider credentials and unsupported module-specific state are not imported.
- Added an income/expense ledger with category budgets and local totals, expense-by-category visualization and a six-month income/expense chart grouped by local transaction dates. No bank connection or financial transaction is performed.
- Added native Chat with persistent local conversation history and optional OpenAI-compatible responses. Each outbound message requires explicit approval and sends only that message, without attaching saved history or other Compass data.
- Added a step-based native mission runner with explicit start, per-step completion, persistent progress, completion state and reset. This is a local checklist runner, not autonomous agent execution.
- Added in-vault search across decrypted notes while the encrypted vault is unlocked. Search terms and results remain in memory and are cleared on lock.
- Added a Research source library with explicit public HTTPS page capture. The fetcher restricts schemes and ports, rejects common local/private host patterns, caps response size and accepted content types, and stores a bounded local text snapshot. It does not verify source accuracy or support JavaScript-rendered pages.
- Added offline arithmetic and distance calculators, app preferences and a device-authentication check.
- Added an Apple Calendar view for the next 30 days and user-approved event creation in the default calendar using EventKit. Compass does not edit or delete existing events.
- Added native JSON archive export/import and local notification reminders in Data & Device Tools, including one-time, daily, weekly and monthly repeating schedules.
- Added NATIVE-OFFLINE-CAPABILITY-MATRIX.md to separate working local behavior from remaining feature parity.

These are real native functions, but they are not replacements for the web app's full feature set. Existing web-vault data is not imported automatically. The local SwiftData store is a separate store until a versioned, tested migration format exists.

## Feature migration sequence
1. Inventory web screens, actions, data models, storage, APIs, permissions and tests.
2. Define shared data contracts and versioned migration/export formats.
3. Implement native design system, navigation, settings, diagnostics and accessibility.
4. Migrate offline-safe modules first: tasks, goals, notes, local documents, preferences and read-only views.
5. Implement encrypted vault access and explicit backup/restore. Do not move plaintext vault data.
6. Implement AI provider consent per request, data minimization, cancellation and provider failover.
7. Migrate chat and foreground voice, respecting iOS microphone and background execution limits.
8. Migrate money with read-only connections first. No transactions without a separate explicit approval.
9. Add HealthKit, EventKit, notifications, widgets, Shortcuts and location only with supported entitlements and user permissions.
10. Migrate agents, research and cloud workflows with explicit online consent and visible job state.
11. Add parity tests for every web action, import/export, offline behavior, error state and accessibility path.
12. Run simulator tests, physical iPhone tests, security review and data recovery drills.
13. Produce a new signed install package only after the native app passes the release gate.

## Non-negotiable safety gates
- Keep the existing web release and current installed app usable until replacement acceptance.
- Do not silently copy vault data or credentials between web and native stores.
- Do not send prompts, memories, files or health/financial data to online providers without a clear per-action approval.
- Use Keychain and CryptoKit for secrets and encryption. Never treat ordinary preferences or a file-protection flag as a substitute for vault encryption.
- Do not claim background AI, continuous microphone use, push delivery, HealthKit, CarPlay or App Store distribution without the required Apple capabilities and device tests.
- Never mark a module complete because a navigation tile exists. Completion requires working implementation, parity tests and device verification.

## Current status
Native v2 now has a SwiftUI app shell and offline SwiftData record layer. It includes a device-only encrypted notes vault, read-only HealthKit and EventKit screens, local PDF text extraction, JSON archive transfer and local reminders. These features run without loading the Compass website. They are partial migrations, not full feature parity. Existing web-vault decryption/import, full planning and money workflows, AI provider adapters, native voice, agent execution, research services, cloud sync, connected account flows, parity tests and physical-device verification are not complete. The simulator workflow has been repeatedly cancelled by newer pushes and has not yet established a successful compile. Do not replace the installed app or merge this branch until the native feature and data-migration gates pass.
