# Compass native 1.6 · Build 37

## Build 37

Use the connection checks below to get a status-only report on this iPhone. Review new alert schedules with the Once or Repeating filter. Use Unread only and title search to find past notifications. Cash planning displays changes around a zero line, with underlying amounts kept in text. Word templates, working-copy code edits and photo controls preserve explicit export and review actions.

## Build 36

In Settings, open Privacy → Remembered access and drafts → Live account checks. Check connections reads the configured server, Groq model catalog where supported and Google authorizations. Plaid reads are optional and may incur fees. A configured credit provider does not establish live access. In Compass Cloud use Verify cloud identity now after signing in. No passwords or tokens belong in screenshots.

## Build 35

Friday draws long replies in successive passages. Pin to pause and tap the text for the complete reply. Device-only cloud sessions renew when needed. Turning off remembering removes the saved sign-in. Voice permissions, provider access, destructive actions and backup approvals remain separate. Test expired sessions, offline sign-out and reinstall with the original signing identity before relying on restoration.

Use the branch compass-1-6-native in Codemagic. Keep a verified offline backup and your current installation. Use your original signing team and personal app identifier. GitHub IPAs require signing. See README.md and RELEASE-1.5.md for prior setup, vault compatibility and rollback.

## Focus and alerts

Home, Planner, More, Settings, Bills and Spending lead to the native dashboard. Personal requires no new signing capability. Grant notifications, enable the desired sources, check Lock Screen permissions and schedule a test. Alert text defaults to a generic message. Review pending completions after unlocking. Alert settings and schedules are local to this phone. Existing alerts keep their original delivery rules.

Try “Start a 15 minute focus timer”, “Start a Pomodoro” and “Set a local reminder to stretch in 30 minutes” with Friday. Confirm each action. Compare pause and resume across a restart and check session history. Test denied permissions, Settings recovery, notification actions and recurring reminders through a quiet period. Check location entry and exit on a real device. Calendar alerts cover timed events. The nearest notifications are scheduled within the shared iOS limit of 64. Reopen periodically for refreshed source snapshots and rolling repeats. Background refresh is opportunistic. Notification history reflects deliveries the app can observe. Quiet hours delay timed dashboard alerts and silence location sounds. System Focus, sounds and previews remain under iOS control.

## Choose the package

- Personal is the iPhone-only build for the existing workflow. It omits Apple Health, Watch and widgets.
- Personal Plus uses the same com.compasslifezero.personal identifier and adds HealthKit read access, a Watch companion and widgets. Choose one edition. Installing with the same identifier and signing identity can replace the current app. Use the signed Personal Plus Codemagic workflow only with matching Apple ad hoc profiles, registered phone and Watch, and the required capabilities. Provision com.compasslifezero.personal.watchkitapp and com.compasslifezero.personal.widget. Enable group.com.compasslifezero.rebuilt on the phone and widget profiles and HealthKit and Push Notifications on the phone profile. Also provision com.compasslifezero.personal.watchkitapp.day for the Watch complication.
- Test on a signed device before relying on any automation. Roll back using your prior signed build and verified backup with sync paused. Do not replace a newer vault with an older client.

## Changes and acceptance checks

1. Run a mixed local action sequence or a linked task chain of up to 20 steps. Review before saving. Confirm changes are rejected if reviewed targets have changed. Calendar and reminder writes remain separate.
2. Test relevant conversation recall, confirmed preference corrections and connection recovery. Optional on-device responses require supported hardware and an available Apple Intelligence model on iOS 26 or newer.
3. Try repeat that, speak slower, repeat proposal, remove last action and stop listening. Voice mode requires the foreground and an unlocked app.
4. Select one line on an unrestricted, unrotated PDF page and choose Markup → Replace selection in place. Preview and undo before export. This preserves appearance by flattening the rest of the page into an image. Searchability outside the new text on that page is lost. Use the original for archival or accessibility needs. This is not secure redaction.
5. Try Word merged cells, shaded callouts and PDF page insertion as a picture. Export a copy and reopen it. Embedded PDF pictures are static.
6. Try 1,000 rows per sheet, columns A–H, cross-sheet formulas, statistical and rounding functions. Cross-sheet formula autofill is excluded.
7. Deploy the matching backend before checking Google all-day dates and publishing events. Calendar write access is required. Compare linked Google and authorized Apple events, including free events. Recheck a proposed time for a writable, nonrecurring Apple event in a conflict and confirm the change in Apple's editor.
8. Review new routine conditions. Background calendar checks and encrypted vault sync are opt-in. iOS controls refresh timing. Sync requires protected data, stops for conflicts and does not approve deletions in background.
9. Verify Apple permissions, companion pairing and widget updates in Personal Plus.
10. Check large text, VoiceOver, contrast, Reduce Motion and small displays in Home, Planner, unlock and workspace navigation.

## Build 9 checks

- Open Day in focus on Home. Check the tour, motion settings, timeline, creative studio, Friday command center, Life projects and Money and wellness. Test suggestions against your own records before acting.
- In Recovery, test a sealed note and three checkpoint rotations with a spare data set. Keep the original recovery key separately. Restoring requires your review. Files outside the database need separate backups.
- On Personal Plus, test Health authorization, Watch transfers and revocation, the year complication, and focus Live Activities. Verify Watch completion defaults to review. Optional preapproval expires on app lock or after one hour.
- To enable generic APNs reminders, deploy the matching backend and set ENABLE_APNS=true, APNS_TEAM_ID, APNS_KEY_ID, APNS_PRIVATE_KEY and APNS_BUNDLE_ID=com.compasslifezero.personal in server secrets. Set APNS_SANDBOX=true only for development tokens. Test registration, scheduling and removal on a signed phone. No service credentials ship in the app.

## Build 11

- Open Settings → Remember this device. This opts into automatic Face ID or passcode prompts on this installation for a chosen period. Forgetting the device removes the reminder. Disconnect accounts separately.
- Use Ask Friday across tabs and the code button to edit live command aliases or encrypted working copies of native sources. Existing action confirmations remain in effect. Export edits and rebuild to run changed Swift. The app does not execute arbitrary code.
- Turn on chat archiving for draft and history recovery. The planner, local alerts, goals, Daily log and code editor keep unfinished drafts on this device. Cancel a new task or goal to discard it. Temporary permissions and action approvals are intentionally separate from durable preferences.
- In Money and wellness, set monitoring, planning and pantry preferences. Check trends with synthetic data before relying on suggestions. Automatic adjustments are opt-in. In Life projects review public topics before enabling searches. Source comparisons are evidence aids. Remote answers require configured services.
- Settings → Workflow recovery lists retries. Device-only files use Keychain-backed authenticated encryption and automatic mirror repair. Keep independent exports of saved records. Recovery after database loss still requires an authenticated backup and review.
- In Personal Plus, opt into HealthKit workout synchronization and Watch questions. Verify import and deletion with test workouts, check paired-device connectivity and revoke access. Personal retains phone-only signing.

## Build 12 • Personal

1. Back up before updating and preserve the signing team and bundle identifier. Personal has no new entitlements. Use the Personal IPA. The two Watch items remain excluded.
2. Ask Friday sits at the top. Try “open workload”, “read my bills”, “turn on animations” and “open Tasks then add task Call Sam”. Say “list pages” to discover destinations. The wave, compass sweep, chat transitions and charts follow Settings → App animations and iOS Reduce Motion.
3. In Settings → Friday action permissions, review the independent action scopes. Opt into task creation and any additional scopes. Test “build project Launch with outline then draft then review” with a limit of nine or more and project permission. Review receipts and task risks. External writes, AI plans, protected categories and completions still prompt. Direct page commands use supported Compass actions. They cannot operate arbitrary controls in another app.
4. In Friday settings enable active hands-free conversation and optionally continue on pages. Test stop, cancellation, Bluetooth and interruption. On-device context recall is optional. “Recall my trip” searches local excerpts. Use explicit memory correction and review. Test a Gmail scan with an authorized account. Header limits of 10 and 20 require the updated server.
5. Open the code editor to find, replace and check a working copy. Checks are simple text scans. Export and rebuild Swift to execute changes. Test bill, research and mail drafts across a lock and relaunch. Clear the local mail draft separately after sending.
6. Verify the workload and bill charts using known records. Test Dynamic Type, VoiceOver, Reduce Motion and restoration of preferences. Check numbered working copies of DOCX, XLSX and PDF documents before sharing. PDF edits render page artwork to pixels. Retain the original. Embedded charts are pictures. Use numeric exact matches for lookups.
7. Review the opt-in sync-on-save, checkpoint, retry and integrity tools with test data. Verify email codes and Google conflict moves with configured test accounts on the new server. Only eligible standalone timed events can move. iOS controls background time. Never discard the original database or independent recovery key when testing.

### Starting Friday from outside the app

Say “Siri, start Friday in Compass”. Authenticate and allow speech recognition and the microphone on first use. Try a custom phrase using iOS Settings → Accessibility → Vocal Shortcuts. For a brief request without launching the interface, enable Settings → Start Friday outside Compass → Allow authenticated quick requests. In Apple Shortcuts add “Friday quick request” with Request set to Ask Each Time. Use “next task”, “show my habits”, “review my day” or “add task Call Sam tomorrow at noon”. Siri asks for confirmation before saving. Turn off the permission to disable private access. Voice availability depends on iOS and language settings. No permanent microphone or continuous background app execution is required.

## Build 13 • Personal

- The floating gold ring replaces the top bar. Tap for conversation, double tap for listening, hold for quick commands and drag to move. Reduce Motion, VoiceOver and Low Power Mode limit movement. In Friday settings, opt into suggestions, select sources and set quiet times. Remote tone and specialist behavior require the matching backend.
- Review provider status before enabling financial monitoring. Hourly transaction and daily credit checks depend on authorized server integrations. Forecasts use recorded history. Verify imports and estimated savings before making decisions.
- Review each Project 365 plan before starting. Use the phone alert test to check mirroring on a paired Watch. Personal excludes the native Watch app, widgets, Live Activities and direct HealthKit access.
- Save original Office and PDF files separately. An edited export can lose unsupported formatting. PDF text overlays are removable and leave the original text accessible.
- Keep an independent backup before upgrading. Rehearse recovery and inspect discrepancies. This covers supported record types only. Keep separate copies of preferences, files and account recovery material. Never send your recovery key to anyone.

## Build 14 • Assistant tab repair

Open Assistant for the conversation, keyboard, microphone and send control. Tap the black hole above the chat for voice or the sliders for quick commands, settings, history and code. Minimize to return to your previous tab. The roaming control is attached to the app view itself and no longer creates another window. If you previously disabled the roaming control, use Settings → Living Singularity settings → Return to the upper right.

## Build 15 • Gravity

Friday roams on the Assistant tab as well. The waveform above chat controls listening. On another tab, tap the black hole for chat, double tap for voice, hold for commands or drag it to reposition. Living Singularity settings include gravity, radius, density, speed, voice amplitude, personality, initiative and quiet periods. Existing saved sizes take precedence over the 48 pt default.

The Metal effect samples participating cards, text and graphics in their original places. System views, keyboards and unmodified surfaces stay flat. Low Power Mode, VoiceOver and Reduce Motion suspend lensing. Save a backup and verify upgrade, touch handling, motion, thermals and energy on your iPhone.

## Build 16 • Touch handling

A circular native touch surface separates single tap, double tap, press and drag from the animation timeline. The Assistant tab still opens directly to chat.

## Build 17 • Settings and gravity

Settings has a fixed Hide Friday action and a visibility switch in its first section. The companion is decorative on Settings. All touch input there belongs to the page. Open Living Singularity settings to preview size (30–80 pt), distortion (60–180 pt radius), gravity (0–100%), disk brightness, density, speed and voice response. The preview uses the same Metal shaders and does not activate the microphone. Motion and lensing remain subject to accessibility, keyboard and power settings. Real device validation is required.

## Build 18 • Rotation and visible lensing

Settings → Living Singularity settings → Start rotation, gravity and roaming enables movement and restores visible effects. iOS Reduce Motion and VoiceOver remain respected. Low Power Mode runs a reduced-rate disk and lighter lens instead of turning gravity off. The body uses display-linked rotation. The heavier spiral pixel displacement is limited to participating SwiftUI content. The keyboard, sliders and system controls keep their original hit targets. Measure frame rate and power use on the phone before treating this as device-verified.

## Build 19 • Motion, routing and lens coverage

The gold disk has a brighter orbiting filament. Friday steers around visible controls, can park near a current chat message, focus timer or deadline, and maintains momentum when the viewport changes. More calendar, project, financial, training, memory and document views bend locally. Editor controls retain their native drawing and touch targets. Settings excludes the companion from touch and accessibility navigation. Serious thermal pressure uses the reduced animation budget.

On iPhone, test the visible rotation with roaming off, then turn roaming on and watch a task row bend and recover. Drag Friday and reopen the conversation. Check typing, scrolling, sliders and Hide Friday in Settings. Compare Low Power Mode and Reduce Motion. Use Instruments on a paired Mac to measure frame pacing and energy use before claiming device performance.

## Build 20 • Gravitational chat absorption

The bubble uses a Metal layer effect on its actual SwiftUI content. The default animation lasts 1.5 seconds in each direction. Pin holds the message, Dismiss starts absorption after speech finishes, and holding Friday opens the option to reopen the most recent bubble from this session. Tap a message to expand the conversation. Visual dismissal never writes to the chat archive or permanent memory. Reduce Motion and VoiceOver skip the animation.

Check the bubble near each screen edge and while dragging Friday. Confirm that speaking, a held touch, pinning, and voice input interrupt the reading timer. Measure on hardware with the default particle density and Low Power Mode.

## Build 21 • Native control targets

Friday’s voice waveform now draws over a separate button surface. The Settings visibility switch has an independent accessibility target. The simulator suite exercises pinning, dismissal, reopening and conversation expansion through native controls.

Build 22 uses native UIKit controls in the Friday header and the visibility row. The latest bubble is available at the top of the quick commands sheet.

## Build 23 • Awakening and initiative

Friday wakes in the unlocked foreground. Local candidate ranking considers obligations, setup and optional authorized calendar conflicts, memory matches and goal milestones. Dismissing a suggestion reduces that topic’s priority. Pinning or opening it increases priority. Personal details remain subject to existing source and title preferences. Casual and greeting variations can use available on-device Apple Intelligence. No remote model calls run in the proactive loop.

Wake, greetings, proactive suggestions and speaking are on by default. Automatic microphone activation, continuous listening, cross-page voice, calendar checks and saved chat restoration require their respective settings. Automatic microphone activation requires existing microphone and speech recognition access. Speech and recognition take turns. Test a real headset, lock and unlock, app switching, interruptions, speech pickup, quiet hours and a long conversation on iPhone.

## Build 24 • Overlay boundaries and awakening regression

The root overlay limits interaction to the moving circle and visible bubble. Decorative views stay hidden from accessibility navigation. A launch test checks one foreground greeting with automatic audio off. Check speech, device permissions and real frame pacing separately.

Build 26 gives the floating layout only the diameter of the orb. Bubble transitions are tied to the individual message so a departing view cannot interrupt its replacement.

## Build 28 • Conversation from the orb

One Assistant session owns the chat and voice loop above the native tabs. To answer a greeting, tap Reply or double-tap Friday. For automatic turns, grant speech and microphone access manually and opt into automatic listening, listening after replies and continuation across pages. Say “stop listening” to end. When voice interruptions are enabled, say “Friday, wait” and wait for the microphone before speaking. Playback recognition requires local speech support.

Try “less sarcasm” or “give me fewer suggestions”. Saved chats and on-device recall remain opt-in. Try “run workflow add task Read then prioritize it then list urgent tasks”. Independent actions follow the existing action permissions. Otherwise, confirm the preview.

## Build 29 • Friday-led conversations

In Settings → Living Singularity settings → Awakening and conversation, choose Enable Friday-led voice conversations. Grant microphone and speech recognition access. Leaving Settings allows the next eligible greeting. Existing quiet hours, frequency limits and dictation review remain in effect. Interruption during speech is a separate opt-in. A conversational yes can continue a question about tasks or goals. It cannot authorize a workflow. Pending action proposals retain the existing confirmation rules.

## Build 31 • Liquid Glass and orbital dialogue

Settings → Appearance adjusts surface transparency. Increased contrast or Reduce Transparency keeps the surfaces opaque. Check both light and dark system appearance, the More grid, native search, sheets, lists and the Settings switches.

Friday's floating dialogue curves around the existing field. Tap Reply to open the keyboard in the active conversation, or tap the microphone to speak. Hold the microphone for Mute. Pin pauses automatic absorption. Open quick commands to reopen the last dialogue. Test near the corners and over light and dark content with large text. Check the curved text and final disk flare with motion enabled on an iPhone. The simulator cannot establish battery use or sustained frame rate.

## Build 33 • Reply from your workspace

Tap Friday or Reply for a multiline composer on the current page. The microphone dictates into the draft for review. Double-tap the orb for voice conversation. A tap on the floating dialogue itself still opens the full conversation. The previous Build 31 tab change for Reply is superseded.

Allow page context in Living Singularity settings to ask “Help here”, “What is missing?” and “Jump to” followed by a section name on pages with a section strip. Hold a section button to choose where the page starts. Blank field checks cover participating fields and stay local. No field contents are copied to chat. System contact pickers, the camera, system message composers and permission prompts retain control of their own screens.
