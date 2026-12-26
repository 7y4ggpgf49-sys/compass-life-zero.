# Compass native

The iOS 17 app uses SwiftUI and SwiftData. Local commands start enabled. Type “My day”, “Add goal Save”, “Remember my gym schedule”, or “Create tasks for tomorrow: Gym; Edit photos”. Tasks use the current clock time. Notifications are separate under More → Reminders.

## Transfer from the encrypted web backup

Choose More → Import backup and select a version 1 Compass JSON backup up to 4.5 MB. Verify on device with the original passphrase. Confirm the preview to insert missing task, goal and memory IDs. Existing records are skipped. Keep the original backup. The transfer excludes chat history, logs, bills, attachments, credentials and preferences. Native sync uses its own recovery key. The daily log and Studio drafts stay local. Deleting local records does not propagate to the cloud and syncing may restore them.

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
