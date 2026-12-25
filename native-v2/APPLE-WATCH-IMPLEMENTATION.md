# Compass Apple Watch companion

## Scope

The Watch companion is a separate watchOS 10+ target paired with the native iPhone app. The iPhone app remains the source of truth for Planning records. The Watch app provides glanceable and quick-action workflows.

## Six feature areas

1. Health and activity: read today's steps and active energy from HealthKit after permission, show heart rate during a supported workout, and save explicitly started workouts to Apple Health.
2. Workout mode: start strength or boxing workout sessions, end and save sessions, and run a one-minute rest timer.
3. Quick actions: view the latest open Planning tasks, complete a task, and send a short dictated note to the iPhone app.
4. Voice: Siri App Shortcut for dictated quick capture, plus Watch dictation in the quick-capture field.
5. Reminders: request notification permission and schedule one-time reminders on the Watch.
6. Watch face: WidgetKit accessory complication reads task-completion totals from a Watch app group and refreshes after task sync.

## Sync and privacy

- WatchConnectivity transfers task completion and quick-capture events to the iPhone.
- The iPhone receives task updates and writes them to its local SwiftData store.
- HealthKit access is requested at point of use. Compass does not upload HealthKit records.
- Workout sessions are started only after a user action. No background workout starts.
- Quick-capture text is bounded to 500 characters.
- Task sync is bounded to 30 records and task titles to 120 characters.
- Reminders are scheduled only after notification permission is granted.
- Watch face progress is stored in the Watch-only app group shared by the Watch app and complication.

## Build and release status

- watchOS app target and WidgetKit extension target are defined in XcodeGen.
- iPhone target embeds the Watch app target.
- Native CI includes a watchOS Simulator build.
- Simulator compilation, real Watch installation, HealthKit permissions, workout recording, complication refresh, notification delivery, and iPhone/Watch pairing remain unverified until the new CI run and physical-device tests complete.
- Apple signing and provisioning are still required for installation on a physical iPhone and Watch.
