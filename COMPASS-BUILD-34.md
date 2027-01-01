# Compass Personal 1.6 · Build 34

[Native source](https://github.com/7y4ggpgf49-sys/compass-life-zero./tree/736f907/ios-rebuild) · [IPA build](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52573347047) · [Primary validation](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52573357427) · [Intel simulator](https://github.com/7y4ggpgf49-sys/compass-life-zero./actions/runs/52575994806)

## What was checked

The Personal catalog walkthrough mounted all 64 available destinations, checked the orb frame, submitted “Help here” through the shared session with page context enabled and matched the workspace in the response. This ran with an in-memory store. The separate Home test tapped Reply, typed into the keyboard without another tap, sent the request and checked that the response appeared on Home. Neither test writes to an external service.

The primary iOS 26 simulator passed all 10 UI tests. The native release, clean launch, widget and Watch compilation checks passed. Display callbacks averaged 5.8 Hz and 4.5 Hz in the two simulator probes and stalled for up to 2.82 seconds. This leaves a performance concern. No physical iPhone frame rate has been measured. On the Intel simulator the fixed-position disk moved slightly with roaming disabled and the glass slider stayed at 65% during the adjustment test. Both checks passed on the primary runner. Physical frame rate, actual microphone and Bluetooth routing, system permission prompts, VoiceOver, and the live integrations still require device validation.

## How to use Friday

Tap the orb or Reply to type. The microphone inside the composer dictates a draft. Double-tap the orb for a voice turn. Tap dialogue to expand. The full conversation remains optional. Page context is opt-in. “What is missing?” checks participating visible blank field labels. No field values are copied by that check. “Jump to” followed by a section name works on pages with section shortcuts. Hold a section shortcut to choose the opening section. System-owned pickers and communication sheets keep their own controls.

## Workspace results

Every row passed the local page-help walkthrough. The middle column includes new features and retained behavior. A pass does not certify all controls, account operations or a unique layout on that page. Shared forms and lists remain in the app. The last column is the next targeted test, not a result.

Workspace | Surface and Friday support | Interaction and operation | Remaining validation
---|---|---|---
1 Life systems | list. Guide, local lens | Category search hides unrelated links and explains a missing match. | Check a search result opens with the chosen log type.
2 Insights and alerts | list, chart, progress, picker. Guide, local lens, section commands | Jump between alerts, targets and weekly totals. The chart still follows the selected track. | Compare a zero target with a nonzero target.
3 Local specialists | form. Guide, blank fields | Choose a team preset, select individual roles or reset the roster before a local report. | Test a saved team against a second set of inputs.
4 Tools | list. Guide | Search tools by name. Calculations now have a live result, input reset and sharing. | Check the units and invalid-input behavior of each calculation.
5 Progress and habits | list, progress, picker. Guide, blank fields, local lens | Priority, goal and habit controls remain grouped by activity. | Check a weekly review across a time-zone change.
6 Documents and spreadsheets | form, scroll, editor, picker, navigation. Guide, blank fields, local lens | The existing word processor and spreadsheet retain separate editing tools. | Round-trip real documents with styles, merged cells and images.
7 Photos and PDF | scroll. Guide, local lens | Separate photo and PDF entry points replace a settings list. | Compare exported copies with the original files.
8 Daily log | form, chart, picker. Guide, section commands | Jump between seven-day trends, data entry and history. | Verify each unit against saved log entries.
9 Studio | editor. Guide | Draft editing, attachment import and local export remain in the writing surface. | Check cancellation and recovery on large files.
10 Agents | form, progress, picker. Guide, blank fields | Filter jobs that have never run or whose most recent run failed. | Compare against the live server queue.
11 Research and free AI | form, progress, picker. Guide, blank fields | Public research retains source choices and cited results. | Test offline fallback and service errors.
12 Mail | form, editor. Guide, blank fields, section commands | The message editor includes word count and shortcuts to the linked inbox. | Check Mail cancellation and Gmail authorization.
13 Compose text or email | form, picker. Guide, blank fields | Channel selection, recipients, templates and attachment review use the existing composer. | Verify system handoff and back navigation without sending.
14 Import backup | form. Guide | Backup verification and review retain the dedicated passphrase controls. | Rehearse import on an isolated signed device.
15 Tasks | list, picker, navigation. Guide | Filter by today, late or completed, then search titles. | Verify overdue boundaries and task editing with keyboard open.
16 Goals | list, gauge, navigation. Guide, local lens | A circular completion gauge accompanies the active goal count. | Verify the gauge after toggling and deleting a goal.
17 Calendar | list, picker. Guide, local lens | Calendar authorization, event creation and the month ahead share the event list. | Compare all-day, recurring and time-zone cases on device.
18 Reminders | form, picker. Guide, section commands | Jump from permissions to reminder creation and schedule review. | Verify actual local delivery and permission recovery.
19 Memory | list, memory map. Guide, local lens | Memory relationships, search and access grants remain separate. | Test conflicting preferences and revocation.
20 Encrypted sync | form, progress. Guide | Encrypted sync keeps recovery controls separate from chat. | Restore across two authorized devices and compare conflicts.
21 Finances | list. Guide, local lens, section commands | Jump among local records, accounts, recent transactions and credit history. | Verify provider freshness after reconnecting.
25 Routines | form, picker. Guide, blank fields, local lens | Filter scheduled and paused routines without changing their run state. | Check snooze and retry following a restart.
26 Profile | list, progress. Guide | An unanswered-only view follows interview progress. | Check skipped topics and editing a previously saved answer.
27 Health coach | list, chart, picker. Guide, section commands | Move from wellness logs to coaching while retaining metric charts. | Check dates and units against known entries.
28 Growth | list. Guide, local lens, section commands | Jump among skills, challenges and achievements. | Check the achievement boundary after a new entry.
29 Projects | list, progress, picker. Guide, blank fields, local lens | Switch the project board between photo shoots and milestones. | Verify that changing the filter preserves a draft.
30 Milestones | list, progress. Guide, blank fields, local lens | Goal progress and measurable targets retain their dedicated editor. | Check changing units on an existing milestone.
31 Practice | form, picker. Guide, blank fields, local lens, section commands | Move directly between recall, practice creation and the card library. | Check due dates after grading a card.
32 Documents | list, progress, picker. Guide | A missing result now offers filter reset or an empty-library state. | Try indexed copies with overlapping tags.
33 Monitoring | form, progress, picker. Guide, blank fields | Public topic monitoring retains cadence and change filters. | Validate a changed source against its saved baseline.
34 Google | list, progress. Guide, local lens | Account links, access verification and events use the Google service controls. | Test token renewal and permission denial.
35 Adaptive schedule | form, progress, picker. Guide | The planning window and capacity controls drive a proposed schedule. | Review a day with no free blocks.
36 Evidence notebook | list, picker. Guide | Claims and citations remain in the evidence reviewer. | Check editing and export of a reviewed claim.
37 Bills | list, picker, navigation. Guide, local lens | Filter overdue, seven-day and thirty-day obligations with a window subtotal. | Verify recurring payments and local currency rounding.
38 Offline recovery | form. Guide | The offline recovery page retains verification before restoration. | Check an invalid passphrase and an interrupted restore.
39 Saved chats | list, scroll, picker. Guide | Search saved transcripts within a week, month or all time. | Check deletion in a filtered transcript list using test data.
40 Money history | form, chart, progress, picker. Guide, blank fields, section commands | Jump between spending limits and balance history. | Check month boundaries and negative net worth.
41 Guided programs | form, scroll, progress, picker. Guide, blank fields | The horizontal session strip previews dates and total time. Select a date to shift the start. | Check the revised schedule before saving.
42 Calendar comparison | form, progress, picker. Guide, blank fields, local lens | The calendar comparison view retains range and overlap review. | Compare the same event from two authorized providers.
43 CSV transactions | list, progress, picker. Guide | Inspect inflow and outflow subtotals without changing which rows will import. | Verify duplicate detection and mixed signed amounts.
44 Related memories | list, progress. Guide | Search now supports cancellation and empty-memory recovery. | Compare ranking with and without local language resources.
45 Graphics | scroll, picker. Guide, blank fields | The image preview remains separate from aspect ratio, theme and export controls. | Check PNG dimensions and text clipping.
46 Saved shortcuts | form. Guide, blank fields | Shortcut names stay local until a confirmed handoff. | Try an unavailable shortcut and return to Compass.
47 Compass Cloud | form, picker. Guide | Cloud sessions, recovery and schedules remain account-specific. | Test revoked sessions and restore with an authorized account.
48 Daily review | form. Guide, section commands | Jump between priorities, evening review and history. | Verify a saved report and print preview.
49 Daily trends | interactive charts and period picker. Guide, local lens, section commands | Jump among the review period, cash flow, wellness and task trends. | Check selected-day chart values with larger text.
50 Friday command center | list. Guide, section commands | Move between items needing attention, Friday tools and saved reviews. | Compare a saved review with the daily records.
51 Life projects | list. Guide | Category counts, coming events and specialized life record editors remain available. | Review date, amount and state fields in each record variant.
52 Money and wellness | list. Guide, section commands | Section navigation connects coaching, money, training, habits and records. | Check each drill-down and return path.
53 Focus and alerts | scroll. Guide, local lens | The alert dashboard retains timers, upcoming alerts and delivery controls. | Verify lock-screen delivery, haptics and background recovery.
54 Day in focus | list, canvas, progress, picker, timeline. Guide, section commands | The existing day visualization links to timeline, biometrics and creative tools. | Measure animation cost with Reduce Motion and Low Power Mode.
55 Compass code | list. Guide, section commands | Jump between phrase editing and bundled Swift source copies. | Reopen an edited copy and confirm export integrity.
56 Workload | list, chart, picker. Guide | The date range and selected-day plot retain their workload drill-down. | Verify the peak-day calculation across daylight saving.
57 Action permissions | form. Guide, section commands | Jump directly to action permissions, examples, risks and independent changes. | Confirm a revoked permission prevents the next action.
58 Replies | list, picker. Guide | Filter waiting, overdue and possible Gmail replies. | Test matching against live headers before completing a task.
59 Memory audit | form, list, editor, navigation. Guide, section commands | Move between the timeline, possible conflicts and prior versions. | Verify correction history after restoring a note.
60 Workflow recovery | list. Guide, local lens, section commands | Jump from automatic recovery to encrypted local files. | Check retry behavior after simulated network loss.
61 Permissions and diagnostics | form. Guide, section commands | Separate permission inspection from readiness checks. | Verify denied and later restored access on iPhone.
62 Private AI connection | form, picker. Guide, section commands | Connection and security sections stay separate. Credential values are excluded from field guidance. | Test a real connection and provider failover.
63 Bill outlook | list, chart, picker, timeline. Guide | Select a time horizon and inspect the unpaid total by date. | Compare projected dates against recurring bills.
64 Storage integrity | list, progress. Guide, section commands | Jump between the read-only scan and local encryption checks. | Inspect an isolated backup with missing records.
65 Offline coach | form. Guide, blank fields, local lens, section commands | Switch between coaching and teaching a preference. | Reopen a saved correction and check its effect.
66 Command guide | list. Guide | Hold a supported phrase to place it in the in-place composer for review. | Check that drafting alone performs no action.
67 Focus sessions | picker, timeline. Guide, local lens | Timer routines retain session controls, history and statistics. | Check lock, resume and completion on a signed phone.

## Nested interfaces

[Tab and editor inventory](ios-rebuild/WORKSPACE-AUDIT.md#tabs-editors-and-nested-screens) · [Tool plans](ios-rebuild/WORKSPACE-AUDIT.md#tools-and-calculators) · [Life record editors](ios-rebuild/WORKSPACE-AUDIT.md#life-project-record-variants) · [Embedded components](ios-rebuild/WORKSPACE-AUDIT.md#embedded-components-modifiers-and-simulator-fixtures)

The inventory lists source-level evidence for the individual nested views and control labels. Its acceptance paths remain open except where a specific test is identified above. Dynamic variants can share one SwiftUI type. A source scan cannot prove that every possible presentation was reached. The Apple Health and Watch routes are conditional and are excluded from Personal. No additional signing entitlement is required for the in-app composer.
