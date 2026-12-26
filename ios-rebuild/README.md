# Compass native iOS application

This is a standalone SwiftUI iOS app. It does not embed the Compass website or depend on a browser view. It is maintained separately from the existing web app and legacy native folders.

## Current native foundation

- Native SwiftUI application and five native tabs: Home, Planner, Tasks, Goals and Settings.
- Native Face ID or device-passcode authentication through LocalAuthentication.
- Local persistent task and goal records through SwiftData.
- Add, complete and delete tasks and goals.
- Dashboard summaries and upcoming task overview.
- No WKWebView, remote website dependency, API keys or backend credentials in the native target.

## Build and validation

The GitHub Actions workflow generates the Xcode project with XcodeGen, compiles for iOS Simulator, boots an iPhone simulator, installs the app, launches its bundle identifier and uploads the simulator artifact.

Simulator validation does not sign the app for physical iPhone installation. Apple signing and physical-device testing are still required.

## Build locally on macOS

```sh
cd ios-rebuild
brew install xcodegen
xcodegen generate
xcodebuild -project CompassRebuilt.xcodeproj -scheme CompassRebuilt -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## Next native modules

1. Native planner enhancements, recurring tasks and reminders.
2. Calendar integration with explicit permission.
3. Local notifications.
4. HealthKit read-only integration with explicit permission.
5. Widgets and App Intents.
6. Native voice interface and permission-gated location features.
7. Secure sync with the existing Compass backend after defining and validating a native API contract.
8. Apple signing and physical iPhone validation.

The existing web app, browser vault and backend remain unchanged. Native SwiftData tasks and goals are currently stored on this device and are not synced to the web app. Do not add secrets, Apple credentials, API keys or real personal data to this repository.
