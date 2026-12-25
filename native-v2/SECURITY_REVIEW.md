# Compass Native Security Review Package

Status: internal engineering review prepared. Independent external review has not been completed.

## Scope covered by the current source review

The native target contains sixteen workspaces. The internal static review covers the Swift source files declared by XcodeGen and checks the workspace catalog, network clients, credential handling, archive cryptography, local deletion paths, and declared permission flows.

## Controls present in source

- AI provider requests require explicit user approval, HTTPS endpoints, bounded prompts and responses, and a URL session delegate that refuses redirects.
- Research fetches use HTTPS validation, reject common local hostnames and non-public IPv4 forms, refuse redirects, and cap response size.
- Provider API keys are stored in the iOS Keychain with `WhenUnlockedThisDeviceOnly` accessibility and Keychain synchronization disabled.
- Private notes use AES-GCM. Their encryption key is protected by device authentication and marked device-only.
- Encrypted native backups use PBKDF2-HMAC-SHA256 with 600,000 rounds, a fresh 16-byte random salt from the system random source, and AES-GCM authenticated encryption.
- Plain JSON archive exports are explicitly described as integrity-checked, not confidential. Encrypted export is available separately.
- User-facing record deletion routes through a SwiftData transaction and confirmation dialogs for chat, Studio documents, and workspace records.
- Contacts, Calendar, microphone, Speech, Health availability, and notification permission states are surfaced in the permission center.

## Known limitations requiring independent assessment

1. DNS rebinding and public hostnames resolving to private, loopback, link-local, or otherwise reserved addresses are not fully prevented by string validation. Test DNS resolution and connection-time address enforcement on real networks.
2. Review URLSession redirect behavior, TLS trust handling, provider endpoint configuration, request logging, and possible secret exposure in diagnostics.
3. Verify Keychain item accessibility and deletion on supported iOS versions, including device lock, passcode removal, restore, and app reinstall scenarios.
4. Verify backup interoperability, wrong-passphrase rejection, tamper detection, large-file handling, and recovery on a second device. A lost backup passphrase is not recoverable.
5. Verify actual deletion persistence and rollback behavior for every workspace, including SwiftData autosave, transaction failures, app termination during deletion, and database migration.
6. Review SwiftData and file data-at-rest protection, file-protection classes, backups, caches, temporary files, exports, and share-sheet handoff.
7. Verify permission prompts and denial/revocation behavior on physical devices for Contacts, Calendar, HealthKit, microphone, Speech, and notifications.
8. Inspect release entitlements, provisioning, signing, privacy manifests, Info.plist usage descriptions, and third-party dependency inventory.
9. Perform static analysis, dependency review, fuzzing of archive import and URL parsing, and dynamic testing on supported iPhone/iOS combinations.
10. Review privacy boundaries for AI prompts, OCR text, chat attachments, analytics, crash reports, and any future sync provider.

## Independent reviewer deliverables

The reviewer should provide:
- A written threat model and scope statement.
- Findings ranked by severity, with reproducible steps and affected files.
- Evidence for each passed control, not only a checklist.
- A remediation list with owners and retest results.
- A final signed report stating the tested commit, app build, iOS versions, and test environment.

## Release decision

Do not describe this app as independently security-certified or penetration-tested until an external reviewer completes the work above and verifies the exact release commit. Internal source checks are engineering guardrails, not proof of runtime security.
