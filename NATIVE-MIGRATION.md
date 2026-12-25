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
The native v2 shell and module map are scaffolding. Feature parity is not yet complete. The iOS Simulator workflow is the first compile gate. A passing compile validates the shell only, not the migrated feature set.
