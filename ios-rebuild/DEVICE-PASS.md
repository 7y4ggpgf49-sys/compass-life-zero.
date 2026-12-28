# Compass combined device pass

All checks below are **pending**. Record the revision, build, OS, device, account type, observed result and any issue for each ID. Use disposable records and test accounts. Keep private logs and keys off shared reports. Back up existing data before installing over an existing app. Never delete the existing installation to troubleshoot an upgrade.

Run the personal IPA first. Use a separately provisioned full build for checks labelled **Full**. Test the same sample records after locking, reopening and relaunching.

## Voice and authorized data

- [ ] **V1** Start without a backend. Deny microphone, then Speech access separately. Verify each failure provides a recovery path and leaves the microphone idle. Restore permissions and dictate a short task in airplane mode with an installed on-device recognition locale. Record unavailable offline recognition separately.
- [ ] **V2** Add a disposable Apple Calendar event tomorrow and an incomplete Compass task due tomorrow. Include an all-day event, an event ending at midnight and a task due the following day. Ask “What’s my schedule tomorrow?” by text and voice. Verify the local date, relevant events and task only. Deny Calendar access and repeat. Require an explicit access notice and the task. Check backend logs for absence of local agenda traffic.
- [ ] **V3** Enable conversation mode. Test silence, partial transcription, natural endpoint, Friday playback, automatic relisten and manual stop. Switch Bluetooth to speaker, interrupt with an incoming call, lock and return. Check that recording stops when backgrounded and no extra utterance or duplicate task occurs. Try the Irish voice and an unavailable voice fallback.
- [ ] **V4** Save, edit and remove an event on a writable test calendar. Check conflict blocking. Create an Apple reminder, read it through the assistant, mark complete and verify in Reminders. Check that separate local notifications remain intact.

## AI and privacy

- [ ] **A1** Configure the private test backend. Verify provider status, selected model, streaming and error recovery. Force local mode and verify it survives relaunch. Turn memory and history sharing off. Verify that no prior messages, memory or local reports appear in outgoing questions.
- [ ] **A2** Save a local specialist template and run a report offline. Select Secretary, Finance and Chief of Staff. Review an AI mission. Verify no request occurs on opening, inserting or removing a report. Remove a unique test phrase, approve only step one, then compare the backend request with the reviewed text, focus and empty history.
- [ ] **A3** Edit the handoff and fail the second step by disconnecting networking. Restore service and retry. Verify step one remains saved exactly once. Cancel another step mid-stream and verify no partial answer is saved. Check the 2,000 UTF-16 unit limit with emoji. Verify failed, cancelled and completed outcomes separately.
- [ ] **A4** Save a cited research report to Studio. Try a supported verdict with one host, then two distinct HTTPS hosts. Confirm only inspected links are saved. Verify a conflicting claim remains labelled as the user's assessment.

## Planning and life systems

- [ ] **P1** Make B depend on A. Try to finish B and to make A depend on B. Both should be blocked. Finish A then B. Complete a weekly repeating task twice by reopening it. Require one future successor. Review overdue recovery, cancel once, then approve and check tomorrow's wall-clock times.
- [ ] **P2** Add a habit with a skill area. From a recorded baseline, one check-in and one completed task should add 35 XP. Undo the check-in and verify a decrease of 10 XP. Confirm branch reassignment, ten-day levels, streaks and relaunch persistence.
- [ ] **P3** Set a goal at 2 of 10 chapters, deadline eight days away and four checkpoints. Expect 4, 6, 8 and 10. Save twice and check for duplicate tasks. Completing tasks must leave the measured value at 2 until explicitly edited.
- [ ] **P4** Save a faith reflection and a learning session with a next task. Verify the next task is due tomorrow. Reveal and self-grade separate recall cards. A miss should schedule tomorrow and a first success three days later. Check the same card cannot be graded again today.
- [ ] **P5** Create a photo project, two shots, two labor hours at $50, $25 expenses and 20% markup. Expect $150 before tax. Mark one shot complete. Verify the share preview lists one completed shot, cancel sharing, then reopen the project.
- [ ] **P6** Create a monthly bill due January 31. Record payment with a different actual amount. Verify one expense at the actual amount, February's last day at the scheduled amount, then March 31. Disable expense creation on the second payment. Confirm no transfer or duplicate entry occurs.

## Health and Watch

- [ ] **H1** Set 101 g of protein across three meals. Verify 34, 34 and 33. Log a meal, inspect both daily totals and select chart dates with missing observations. Check one high-effort training session caps the suggested duration at 35 minutes. Add sessions twice and look for duplicates. Confirm the boxing timer pauses on backgrounding.
- [ ] **H2** Import a small extracted Health XML file with duplicate water readings, protein, food energy, exercise minutes and one unsupported measurement. Cancel the preview, then approve and repeat. Require no writes on cancel and no duplicate category-day totals. Try malformed XML, custom entity declarations and a file above 64 MiB. Verify no partial saves.
- [ ] **H3 Full** Grant selected HealthKit types only. Compare daily measurements with Health using the same time window. Verify missing values remain unavailable, pulse and weight carry sample dates and overlapping sleep stages are counted once. Revoke access and refresh.
- [ ] **W1 Full** Pair the Watch, disconnect temporarily and send two different summaries. Reconnect and verify latest totals, receipt and restart persistence. Confirm no task titles before opt-in. Share titles, request completion offline, reconnect, and verify no completion while the phone is locked. Approve on the unlocked phone, then verify duplicate delivery cannot reopen a task.
- [ ] **W2 Full** Request a task with an unfinished prerequisite. Verify approval is blocked until the prerequisite is complete. Dismiss another request. Revoke sharing while offline and verify old requests are invalidated and titles disappear after reconnection.

## Accessibility and preservation

- [ ] **U1** With VoiceOver, large text and Reduce Motion enabled, select stars, edit a memory, filter tool categories and search outside the selected category. Confirm text controls are reachable. Merge two synthetic conflicting statements, undo immediately and compare both originals. A later edit should prevent stale undo.
- [ ] **U2** Test recovery with disposable data in a separate test installation. Compare goal metrics, cards, projects, tasks, habit branches and logs after restore. Verify cancellation and incorrect recovery credentials never change existing data. Document any exclusions from cloud sync separately.

22. In Progress, make a task depend on two tasks that share a common prerequisite. Try to make that shared prerequisite depend on the final task. Verify the cycle is rejected. Confirm planner eligibility and spoken completion stay blocked until both branches are done. Verify repeat and recovery preserve the links.

## 1.3 consolidated device pass

23. Upgrade a backed-up 1.2 container with existing routines. Start a new paused routine, set a weekday and linked prerequisite, reject a dependency cycle, check missing requirements, then resume. Observe exactly one run and no duplicate tasks. Verify snooze, skip, and encrypted export and restore with auto-resume disabled.
24. Compare week and month across DST, a multi-day meeting, a recurring event, a calendar hidden by choice and a completed task. Change access while open. Verify displayed totals and date-specific editing.
25. Review a fictional profile with local-only mode. Apply one preference and verify unrelated substantive settings and secret material remain untouched. Check each optional action and cancel paths.
26. Exercise camera denial, capture and cancellation. Compare metadata, export JPEG and a marked PDF copy, verify originals intact, then review a duplicate index entry and save a packing project.
27. Use non-sensitive drafts, CC and BCC, attachment removal and templates. Cancel Apple Mail, SMS, reminder and event review. Verify there is no silent delivery.
28. Try speaker, headset and disconnection during voice capture. Inspect outgoing context, test long silence and forced interruption, deny resume and verify explicit approval never occurs through a partial transcript.
29. In an authorized sandbox only, check service status, expired ticket recovery and prior-match handling. Never import sandbox data into the live ledger. Verify disabling the bank provider leaves CSV available.
30. On an authorized staging backend verify security review expiry, revoke-all, a wrong recovery key, API redaction, and cancellation of cleanup. Test scheduling across pauses, stale edits, expired leases and worker restart. Keep production unchanged.
31. Review wellness trends with missing days and a prior period. Deny HealthKit, toggle categories and inspect imported XML deletion preview. Full build only, send a redacted Watch briefing, retry a task request offline, confirm on phone, revoke sharing and check stale alert cleanup.
