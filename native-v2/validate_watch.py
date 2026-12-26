#!/usr/bin/env python3
"""Static release gates for the Compass Apple Watch companion."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent
WATCH = ROOT / "CompassWatch"
PROJECT = (ROOT / "project.yml").read_text()
GENERATED_PROJECT_PATH = ROOT / "CompassNativeV2.xcodeproj" / "project.pbxproj"
GENERATED_PROJECT = GENERATED_PROJECT_PATH.read_text() if GENERATED_PROJECT_PATH.exists() else ""
WIDGET_INFO = (WATCH / "CompassWatchWidgets-Info.plist").read_text()
APP = (WATCH / "CompassWatchApp.swift").read_text()
INTENT = (WATCH / "CompassWatchQuickCaptureIntent.swift").read_text()
WIDGET = (WATCH / "CompassWatchWidgets.swift").read_text()
PHONE = (ROOT / "CompassWatchConnectivity.swift").read_text()
APP_ENTITLEMENTS = (WATCH / "CompassWatch.entitlements").read_text()
WIDGET_ENTITLEMENTS = (WATCH / "CompassWatchWidget.entitlements").read_text()

checks = [
    ("Watch app target", "CompassWatch:" in PROJECT and "platform: watchOS" in PROJECT),
    ("Watch app embedded in iPhone app", "- target: CompassWatch\n        embed: true" in PROJECT),
    ("Watch complication embedded in Watch app", "- target: CompassWatchWidgets\n        embed: true" in PROJECT),
    (
        "Widget extension target",
        "CompassWatchWidgets:" in PROJECT
        and "GENERATE_INFOPLIST_FILE: YES" in PROJECT
        and "INFOPLIST_KEY_NSExtension_NSExtensionPointIdentifier: com.apple.widgetkit-extension" in PROJECT
        and "CompassWatchWidgets" in GENERATED_PROJECT
        and "com.apple.product-type.app-extension" in GENERATED_PROJECT
        and "NSExtension_NSExtensionPointIdentifier" in GENERATED_PROJECT
    ),
    ("HealthKit usage description", "INFOPLIST_KEY_NSHealthShareUsageDescription: Read activity and workout data" in PROJECT),
    ("iPhone companion identity", "INFOPLIST_KEY_WKCompanionAppBundleIdentifier: com.compasslifezero.nativev2" in PROJECT
     or "WKCompanionAppBundleIdentifier: com.compasslifezero.nativev2" in PROJECT),
    ("WatchConnectivity task sync", "request_tasks" in APP and "complete_task" in APP and "request_tasks" in PHONE),
    ("Completed task progress sync", 'category.hasPrefix("Task|")' in PHONE and "&& !$0.isComplete" not in PHONE),
    ("Watch quick capture bridge", "quick_capture" in APP and "quick_capture" in PHONE and "Siri capture" in PHONE),
    ("HealthKit daily activity", "stepCount" in APP and "activeEnergyBurned" in APP),
    ("HealthKit workout recording", "HKWorkoutSession" in APP and "finishWorkout()" in APP),
    ("Heart-rate display and live updates", "heartRate" in APP and "mostRecentQuantity()" in APP and "self?.updateHeartRate()" in APP),
    ("Workout and rest controls", "traditionalStrengthTraining" in APP and ".boxing" in APP and "Start 60 sec rest" in APP),
    ("Live rest timer", "TimelineView(.periodic(from: .now, by: 1))" in APP),
    ("Permission-gated reminders", "requestReminderPermission() async -> Bool" in APP and "if await bridge.requestReminderPermission()" in APP),
    ("Siri quick capture shortcut", "AppIntent" in INTENT and "AppShortcutsProvider" in INTENT and ".applicationName" in INTENT),
    ("Watch face complication", "Widget" in WIDGET and ".accessoryCircular" in WIDGET and "CompassWatchProgress" in WIDGET),
    ("Shared complication app group", "group.com.compasslifezero.watch" in APP_ENTITLEMENTS and "group.com.compasslifezero.watch" in WIDGET_ENTITLEMENTS),
    ("Bounded Watch payloads", "prefix(30)" in APP and "prefix(500)" in APP and "prefix(120)" in APP),
]
failed = [name for name, passed in checks if not passed]
for name, passed in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {name}")
    if name == "Widget extension target" and not passed:
        print(f"  project.yml target: {'CompassWatchWidgets:' in PROJECT}")
        print(f"  generated Info.plist enabled: {'GENERATE_INFOPLIST_FILE: YES' in PROJECT}")
        print(f"  WidgetKit extension point declared: {'INFOPLIST_KEY_NSExtension_NSExtensionPointIdentifier: com.apple.widgetkit-extension' in PROJECT}")
        print(f"  generated Xcode project exists: {GENERATED_PROJECT_PATH.exists()}")
        print(f"  generated extension target: {'CompassWatchWidgets' in GENERATED_PROJECT}")
        print(f"  generated app-extension product type: {'com.apple.product-type.app-extension' in GENERATED_PROJECT}")
        print(f"  generated extension point setting: {'NSExtension_NSExtensionPointIdentifier' in GENERATED_PROJECT}")
print(f"\n{len(checks) - len(failed)}/{len(checks)} Apple Watch checks passed.")
sys.exit(1 if failed else 0)
