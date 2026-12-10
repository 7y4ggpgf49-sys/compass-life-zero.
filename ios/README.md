# Compass iOS companion

This source builds a native SwiftUI companion, not a replacement for the browser's encrypted vault. It supports device authentication (Face ID/passcode where configured), manual read-only HealthKit export, and local iPhone check-in notifications. It does not upload any health data, automatically grant permissions, synchronize notifications, unlock the web vault, or provide a native background AI service.

## Build

On a Mac with Xcode and XcodeGen installed:

```sh
cd ios
xcodegen generate
open CompassCompanion.xcodeproj
```

For a personal device build, select your own signing team and an available bundle identifier. HealthKit capabilities and entitlements must be approved for that provisioning profile. An unsigned simulator build checks compilation only; real-device permissions, biometrics, notification delivery and HealthKit still need manual testing. App Store distribution, CarPlay, widgets and a complete native voice interface are outside this companion.

## Health export

Unlock the companion, request read-only HealthKit permission, export the JSON to a trusted location, then open the existing Compass website and use Apple Health import. Missing or inaccessible records are omitted, not represented as zero. Delete the unencrypted export when no longer needed. Never commit exported health data, private signing credentials, recovery keys, or provider secrets to this public repository.
