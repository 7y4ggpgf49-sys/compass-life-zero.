# Compass native rebuild

This is a clean, independent iOS project. It does not modify or depend on the legacy `ios/` or `native/` projects.

## Rebuild sequence

1. Generate the Xcode project with XcodeGen.
2. Compile the minimal SwiftUI application for the iOS Simulator.
3. Package and archive the simulator app as a GitHub Actions artifact.
4. Confirm a successful build before adding native capabilities.

The first foundation intentionally contains only:
- SwiftUI app entry point and navigation.
- LocalAuthentication device gate using Face ID or device passcode.
- WKWebView loading the existing Compass website.
- A simple device-status screen.

It does not access the existing browser vault's encryption keys, change backend credentials, request HealthKit or location access, or send private data to a server.

## Build locally on macOS

```sh
cd ios-rebuild
brew install xcodegen
xcodegen generate
xcodebuild -project CompassRebuilt.xcodeproj -scheme CompassRebuilt -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

The GitHub Actions simulator workflow performs the same unsigned simulator compilation and uploads a seven-day artifact. Simulator compilation is not proof of successful installation or runtime behavior on a physical iPhone.

## Staged modules

Only add the next module after the preceding stage compiles:
1. App shell, authentication and website.
2. Navigation, lifecycle and error states.
3. Calendar export.
4. Local notifications.
5. HealthKit read-only export, if signing entitlements permit.
6. Widgets and App Intents.
7. Voice and location, each permission-gated.
8. Physical-device validation and signing.

Keep the existing Compass web vault and backend unchanged. Never put signing certificates, Apple account credentials, API keys, recovery codes or user data in this repository.
