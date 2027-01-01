# Compass native

The iOS 17 app uses SwiftUI and SwiftData. Device commands are handled locally. When a backend is configured, other questions go there unless you enable Local commands only. Type “My day”, “Add goal Save”, “Remember my gym schedule”, or “Create tasks for tomorrow: Gym; Edit photos”. Tasks use the current clock time. Notifications are separate under More → Reminders.

## Transfer from the encrypted web backup

Choose More → Import backup and select a version 1 Compass JSON backup up to 4.5 MB. Verify on device with the original passphrase. Confirm the preview to insert missing task, goal and memory IDs. Existing records are skipped. Keep the original backup. The import also reads supported daily logs, bills and a read-only chat transcript. Review the preview first. Original attachments, credentials, preferences and nested web-only records stay in the backup. Native sync uses its own recovery key. Studio draft text and tags can optionally sync via the encrypted vault. Five daily log groups can also sync by opt-in. Update all clients before enabling log sync, which uses vault version 3. Review conflicts and deletion choices before syncing. Older clients may restore removed records.

## Install from a Mac

Install Xcode with iOS and watchOS support and XcodeGen. From the repository root run

```sh
cd ios-rebuild
xcodegen generate
open CompassRebuilt.xcodeproj
```

In Signing & Capabilities select your team for all three targets. Register unique bundle IDs as needed. Keep the Watch companion ID equal to the iPhone app ID and use the same app group in both entitlement files and both widget data access sites. The signing team must support HealthKit, Watch and App Groups for the full build. Select the CompassRebuilt scheme and a paired iPhone, then Run. Simulator and unsigned release builds do not install directly on a phone.

## Checks

CI checks Swift syntax, offline command routing, synthetic encrypted import and repeat imports, simulator compilation, launch, and unsigned device compilation. A device test is still required for authentication, microphone, notification delivery, Apple Health, Calendar, widgets and Watch connectivity. Never commit credentials. Connected tools require your own HTTPS backend, valid owner token in Keychain, and enabled services. Research schedules depend on server uptime.

## Native edition 1.6 (build 8)

See [release setup](RELEASE-1.6.md) and the [control checklist](WEB-ACTION-MAP.md). If using Codemagic, select compass-1-6-native and preserve your existing Apple team, app identifier and distribution profile. Build the existing target using XcodeGen and the same project spec as the installed app. The alternative GitHub workflow below produces an unsigned package.

Use [PR 12](https://github.com/7y4ggpgf49-sys/compass-life-zero./pull/12) for the candidate. In Actions select **Compass iPhone IPA for Windows**, Run workflow, branch **compass-native-recovery**. Verify the run commit before downloading **Compass-iPhone-Windows**. Extract the ZIP containing Compass-Personal.ipa and Compass-Personal.sha256. From that folder in PowerShell run

```powershell
$expected = ((Get-Content .\Compass-Personal.sha256 -Raw) -split '\s+')[0]
if ((Get-FileHash .\Compass-Personal.ipa -Algorithm SHA256).Hash -ne $expected) { throw "Checksum mismatch" }
```

Keep your prior signed package and back up the phone before updating. Preserve the original Apple ID, team and bundle identifier in Sideloadly. Do not uninstall the existing app. Connect and trust the iPhone, select the verified IPA and device, sign locally, and trust the profile or enable Developer Mode if prompted by iOS. Personal signing may expire. Re-sign before expiry. HealthKit, widgets and Watch require the separate full build. If Compass opens with unexpectedly empty data, stop before syncing. Verify the signing identity and container first.

For rollback, re-sign the previous known-good IPA with the same settings and install over the candidate where permitted. Restore your device backup if needed. Local Daily log entries and drafts are included in optional native recovery slots. Enabling draft sync upgrades the vault format when drafts are uploaded. Older clients cannot read the upgraded vault. Use Offline backup and recovery for these. The new recovery format also covers bill schedules, habits and task plans. Keep a device backup for attachments and settings. Do not overwrite the remote vault to troubleshoot. Revert the PR on the server if deployed. Supabase recovery slots require the separate migration in the release setup.

## One device acceptance pass

1. Unlock with Face ID, background and reopen. Check the app switcher hides private content. Verify existing data before editing.
2. Ask “What's my schedule tomorrow?” with Calendar access denied and then allowed. Compare a timed and all-day event and an open task with their source. Create a test reminder, check it in Reminders and mark it complete.
3. Allow microphone and speech recognition. Test silence, partial text, reply playback, stop, hands-free follow-up and “go to sleep”. Test Bluetooth disconnect and phone interruption. Tap again to resume. Apple voices depend on installed languages. Friday prefers Irish English with pitch 0.94 and default rate.
4. Save your own HTTPS backend and owner token in Settings, test the connection, discover models on the updated Groq backend, and ask a non-device question. Check local-only mode in airplane mode. Backup routing requires opt-in and excludes memory-bearing questions.
5. Try a profile answer, find and edit it in Memory, then delete it. Import a sample CSV twice, inspect duplicate handling, check the month budget and reopen an exported Studio PDF. Cancel a draft in Messages without sending.
6. On a separately provisioned full build check Health permissions, unavailable samples, offline Watch delivery, Dynamic Type, VoiceOver, Reduce Motion and energy use.
