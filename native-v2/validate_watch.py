#!/usr/bin/env python3
"""Static release gates for the Compass Apple Watch companion app."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent
WATCH = ROOT / "CompassWatch"
PROJECT = (ROOT / "project.yml").read_text()
APP = (WATCH / "CompassWatchApp.swift").read_text()
INTENT = (WATCH / "CompassWatchQuickCaptureIntent.swift").read_text()
PHONE = (ROOT / "CompassWatchConnectivity.swift").read_text()
APP_ENTITLEMENTS = (WATCH / "CompassWatch.entitlements").read_text()

checks = [
    ("Watch app target", "CompassWatch:" in PROJECT and "platform: watchOS" in PROJECT),
    ("Watch app embedded in iPhone app", "target: CompassWatch" in PROJECT and "embed: true" in PROJECT),
    ("Widget extension excluded from release", "CompassWatchWidgets:" not in PROJECT and "CompassWatchWidgets" not in PROJECT),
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
    ("Watch app HealthKit entitlement", "com.apple.developer.healthkit" in APP_ENTITLEMENTS),
]
failed = [name for name, passed in checks if not passed]
for name, passed in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {name}")
print(f"\\n{len(checks) - len(failed)}/{len(checks)} Apple Watch app checks passed.")
sys.exit(1 if failed else 0)
