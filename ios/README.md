# Compass iOS companion

This source builds a native SwiftUI companion, not a replacement for the browser's encrypted vault. It supports device authentication (Face ID/passcode where configured), manual read-only HealthKit export, and local iPhone check-in notifications. It does not upload any health data, automatically grant permissions, synchronize notifications, unlock the web vault, or provide a native background AI service.

## Build

On a Mac with Xcode and XcodeGen installed:

```sh
cd ios
xcodegen generate
open CompassCompanion.xcodeproj
```

For a personal device build, select your own signing team and an available bundle identifier. HealthKit capabilities and entitlements must be approved for that provisioning profile. An unsigned simulator build checks compilation only; real-device permissions, biometrics, notification delivery and HealthKit still need manual testing. The 1.1 companion adds a privacy-preserving Home Screen and Lock Screen launch widget, an Open Compass App Shortcut, and an on-device push-to-talk check-in command. Physical device signing, microphone and speech permissions, actual widget display, and notification delivery remain unverified. A full native replacement for the web vault, cloud neural conversation, background voice, App Store distribution and CarPlay remain outside this companion.

## Health export

Unlock the companion, request read-only HealthKit permission, export the JSON to a trusted location, then open the existing Compass website and use Apple Health import. Missing or inaccessible records are omitted, not represented as zero. Delete the unencrypted export when no longer needed. Never commit exported health data, private signing credentials, recovery keys, or provider secrets to this public repository.

## Local voice and widgets

After unlocking the companion, tap Listen on device and say “remind me in fifteen minutes.” Review the transcript and approve the check-in before scheduling. Recognition requires a device that supports on-device English recognition; there is no cloud transcription fallback. The widget and Shortcuts action only open the companion. No private vault data is placed in widgets or App Shortcuts. The native companion and browser vault remain separate.

## Agent workspace (1.2)

After companion authentication, open the specialist team, delegated missions, cloud workers, or priority review directly in Compass web. The web vault remains separately protected. Select the time in On-device notifications and choose Schedule local agent review for a generic iOS notification. This reminder opens the companion; it does not run agents in the background. Agent execution when the web app is closed requires the separately configured private backend. A signed companion must be installed before native features are available.

## 1.3 companion

The companion includes an App Intent for opening the protected app from Siri and Shortcuts, the existing small and lock-screen widgets plus a medium home widget, and a direct link to the web Studio. Device authentication remains mandatory for private companion data. The web Studio has separate vault protection. Existing HealthKit manual export and native local notifications remain read-only/permission-gated. CarPlay is not claimed: compatible app categories and entitlement approval must be assessed with Apple, and any in-car interface would need safe hands-free-only interaction. No CarPlay entitlement or automatic background recording is enabled. Install requires signing and device testing.

## 1.4 companion
The authenticated companion opens the browser intelligence workspace through the #intelligence deep link. Siri and existing widgets still open the protected companion. Browser vault and native authentication are separate. No new entitlements, background mic use, continuous HealthKit data transfer or CarPlay support are claimed. Requires building, signing and physical-device verification for installation.

## 1.5 companion

The iOS workflow builds the ios target. The separate native directory contains an older alternative. The simulator archive expires after seven days. Download CompassSimulator from the workflow, expand both zip layers, then drag CompassCompanion.app into a running compatible iOS Simulator on a Mac. Re-run the build to regenerate the archive.

For a phone, generate the Xcode project as above, configure signing for the app and widget with distinct identifiers under your team, select the phone and run in Developer Mode. Check provisioning for HealthKit. Personal Team testing has capability restrictions. TestFlight, App Store distribution and production remote push require Apple Developer Program access. No APNs credentials, provisioning profiles or distribution certificates are included.

Use Apple Calendar to export the next 30 days. Titles default to Busy. Import through Planner → Apple Calendar companion. Place alerts use one replaceable 200 m arrival or departure notification. Verify location authorization, notification permissions and delivery on hardware. App and widget builds do not establish real device behavior.
