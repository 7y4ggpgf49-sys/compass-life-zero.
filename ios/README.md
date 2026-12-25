# Compass iOS companion

This source builds the Compass iPhone app. It embeds the existing Compass web workspace in WKWebView and adds a separate native companion area. The app requires device authentication before showing either tab. The encrypted web vault remains separately protected. The free Personal Team build omits the HealthKit entitlement. Native calendar export, local notifications, local voice check-ins and location alerts remain permission-gated and require physical-device testing. No native background AI service is provided.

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

The simulator workflow remains a compile check only. The separate `native/` directory contains an older alternative and is not used by the current app target.

For a phone, use the unsigned IPA workflow below and sign it locally with Sideloadly. The project has no embedded Apple signing credentials or provisioning profiles. TestFlight, App Store distribution and production remote push require Apple Developer Program access.

Use Apple Calendar to export the next 30 days. Titles default to Busy. Import through Planner → Apple Calendar companion. Place alerts use one replaceable 200 m arrival or departure notification. Verify location authorization, notification permissions and delivery on hardware. App and widget builds do not establish real device behavior.


## Private iPhone install from Windows (free signing)

The `.github/workflows/compass-ios-device.yml` workflow builds an unsigned device IPA on a GitHub-hosted macOS runner. It does not need a Mac on the user's desk and does not use Apple signing credentials in GitHub.

1. Open the repository's Actions tab.
2. Select **Compass iPhone install build** and wait for the run to finish successfully.
3. Download the **Compass-iPhone-unsigned-IPA** artifact. GitHub retains it for seven days.
4. Extract the artifact ZIP to obtain `Compass-unsigned.ipa`.
5. Use Sideloadly on Windows to sign and install the IPA with the user's own Apple Account. Never place the Apple Account password, device pairing data, certificates, or provisioning profiles in this repository or GitHub Actions.
6. Trust the developer profile on the iPhone if iOS requests it. A free Personal Team signature expires after seven days and must be refreshed.

The installed app opens the full Compass web workspace in an embedded WKWebView after the companion's device-authentication gate. The workspace keeps same-site Compass navigation inside the app, opens ordinary external links in Safari, and displays an offline retry page when a network load fails. This recovery page does not make the remote workspace available offline. The browser vault remains separate and still needs its own passphrase unless trusted-device startup unlock is enabled in that WebKit data store. The Companion tab provides native calendar export, local notifications, local voice check-ins, and other implemented companion tools. Background AI execution is not provided by iOS.

This free-signing configuration intentionally omits the HealthKit entitlement. The Apple Health export button is therefore not available in this build. HealthKit requires an eligible provisioning capability and must not be claimed as working in the free build. Native features still require physical-device testing. The unsigned IPA workflow only proves that Xcode compiled and packaged the app, not that Sideloadly signing, installation, permissions, widgets, microphone, location or notification delivery succeeded.
