# Compass native page inventory and acceptance plan

The Personal build has 65 routed workspaces. HealthKit and Watch are conditional. ID 24 is unused. The source scan includes reusable components, native bridges, view modifiers and test fixtures separately, so these rows must not be counted as distinct user pages.

Each row lists source evidence and a page-specific workflow to exercise. An entry describes implemented code, not a successful device test. A shared form or list remains a shared layout unless additional mechanics are listed. Field guidance sees participating blank labels only with page context enabled. Apple-owned authorization, camera and message screens keep control of their own UI.

For every workflow check VoiceOver order, larger text, Reduce Motion, input recovery, cancellation, re-entry and retention of unsaved changes. For integrations test denied permission, missing data and service failure before using a signed account. Verify results before committing any write.

The simulator catalog test mounts each Personal destination and checks a local conversation through the shared session. It does not exercise every field, data mutation, private service or conditional sheet. Use the build run for pass/fail evidence.

## Personal workspaces

Screen | Visual structure | Mechanics | Operational plan | Usability evidence | Friday | Source
---|---|---|---|---|---|---
1 Life systems (LifeModules) | list | search, drill down | Search life systems by topic. Pick a check-in or open the project that needs attention. | empty state | Guide | [LifeModules.swift](Sources/LifeModules.swift#L5)
2 Insights and alerts (WeeklyInsights) | list, chart, progress, picker | Section jumps and bookmark. drill down | Choose a track and inspect today’s alerts. Set a nonzero target for the measurements you want to follow. | progress, stored setting | Guide, section commands | [LifeModules.swift](Sources/LifeModules.swift#L81)
3 Local specialists (SpecialistDesk) | form | share, drill down | Name the mission, select the specialists and review the local report before saving a template. | error path, stored setting | Guide, blank fields | [SpecialistDesk.swift](Sources/SpecialistDesk.swift#L39)
4 Tools (ToolLibrary) | list | search, drill down | Choose a tool category or search by name. Enter the units shown beside each calculation. | Verify in host | Guide | [ToolLibrary.swift](Sources/ToolLibrary.swift#L4)
5 Progress and habits (ProgressDesk) | list, progress, picker | swipe, hold, drill down, alert, review, async | Pick a goal, habit or project. Record a checkpoint to update its progress. | explicit accessibility, progress, error path | Guide, blank fields | [ProgressDesk.swift](Sources/ProgressDesk.swift#L124)
6 Documents and spreadsheets (OfficeDesk) | form, scroll, editor, picker, navigation | editor sheet, import, export, alert, review, async, live updates | Choose a document or spreadsheet. Open a copy, edit it, then export DOCX or XLSX. CSV keeps values only. | explicit accessibility, error path | Guide, blank fields | [OfficeDesk.swift](Sources/OfficeDesk.swift#L19)
7 Photos and PDF (MediaDesk) | scroll | drill down | Choose a photo or PDF first. Review your edits on the canvas before exporting a copy. | explicit accessibility | Guide | [MediaDesk.swift](Sources/MediaDesk.swift#L9)
8 Daily log (DailyBook) | form, chart, picker | Section jumps and bookmark. search, swipe, drill down | Select a measure, enter today’s value and compare the last seven days. | error path | Guide, section commands | [DailyBook.swift](Sources/DailyBook.swift#L26)
9 Studio (NativeStudio) | editor | import, export, share, drill down, review | Create or reopen a draft. Import reference text or compose a graphic before exporting. | explicit accessibility, error path | Guide | [DailyBook.swift](Sources/DailyBook.swift#L119)
10 Agents (AgentDesk) | scroll, progress, picker | search, drill down, review, live updates | Choose the agent source, supply its public address and review the job before scheduling. | explicit accessibility, progress, stored setting, motion setting | Guide | [MissionControl.swift](Sources/MissionControl.swift#L67)
11 Research and free AI (ResearchDesk) | form, progress, picker | share, drill down | Start with a public topic. Compare sources and save relevant evidence separately from your notes. | progress, error path, stored setting | Guide, blank fields | [Connected.swift](Sources/Connected.swift#L13)
12 Mail (MailDesk) | form, editor | Section jumps and bookmark. drill down, live updates | Enter the subject and draft first. Review recipients and the sending account before delivery. | explicit accessibility, error path | Guide, blank fields, section commands | [Connected.swift](Sources/Connected.swift#L250)
13 Compose text or email (MessageDesk) | form, picker | drill down, alert, review, live updates | Select a delivery method and recipient. Review the filled template before opening the system composer. | error path, stored setting | Guide, blank fields | [MessageDesk.swift](Sources/MessageDesk.swift#L33)
14 Import backup (ArchiveImport) | form | import, async, live updates | Choose an encrypted Compass JSON file and enter its original passphrase here. Verify the preview before importing. | Verify in host | Guide | [ArchiveImport.swift](Sources/ArchiveImport.swift#L5)
15 Tasks (TasksScreen) | list, picker, navigation | search, swipe, editor sheet, drill down, review, async | Start in Open. Use Add task for a title and due date. Review finished items in Completed. | explicit accessibility, empty state, error path, stored setting | Guide | [RootView.swift](Sources/RootView.swift#L557)
16 Goals (GoalsScreen) | list, gauge, navigation | swipe, editor sheet, drill down, review | Add a specific goal and describe what counts as success. Mark it complete when you reach it. | explicit accessibility, empty state, error path | Guide | [RootView.swift](Sources/RootView.swift#L780)
17 Calendar (NativeCalendarScreen) | list, picker | editor sheet, drill down | Allow Calendar access, check the next 30 days and choose an event start and end. | empty state, stored setting | Guide | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1581)
18 Reminders (NativeReminderScreen) | form, picker | Section jumps and bookmark. swipe, drill down, async | Check permission first. Enter a reminder and review recurrence before scheduling. | error path, stored setting | Guide, section commands | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1643)
19 Memory (NativeMemoryScreen) | list, memory map | search, swipe, editor sheet, drill down, review | Choose what Friday can remember. Open a note to review or correct its contents. | empty state, error path, stored setting | Guide | [NativeMemoryViews.swift](Sources/NativeMemoryViews.swift#L5)
20 Encrypted sync (NativeVaultSettingsScreen) | form, progress | drill down, review, live updates | Keep a separate recovery copy before syncing. Never enter a recovery key into chat. | progress, error path | Guide | [NativeMemoryViews.swift](Sources/NativeMemoryViews.swift#L156)
21 Finances (NativeFinanceScreen) | list | Section jumps and bookmark. drill down, review | Compare local spending against your budget. Review linked transactions before relying on totals. | empty state | Guide, section commands | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1753)
25 Routines (RoutineDesk) | form, picker | editor sheet, drill down, alert, review, live updates | Choose a routine template, order the steps and review triggers before enabling automatic runs. | error path, stored setting | Guide, blank fields | [RoutineDesk.swift](Sources/RoutineDesk.swift#L99)
26 Profile (ProfileInterview) | list, progress | editor sheet, drill down | Choose one unanswered topic and review your answer before applying it to Compass. | progress, stored setting | Guide | [ProfileInterview.swift](Sources/ProfileInterview.swift#L4)
27 Health coach (HealthCoach) | list, chart, picker | Section jumps and bookmark. drill down, live updates | Check today’s log against recent trends. Open the training or recovery plan you want to work on. | explicit accessibility, stored setting | Guide, section commands | [HealthCoach.swift](Sources/HealthCoach.swift#L5)
28 Growth (GrowthDesk) | list | Section jumps and bookmark. drill down | Review today’s challenges, then open a skill to record practice and inspect progress. | explicit accessibility, error path | Guide, section commands | [GrowthDesk.swift](Sources/GrowthDesk.swift#L5)
29 Projects (ProjectDesk) | list, progress, picker | swipe, drill down, alert | Select the project type, give it a name and divide it into dated milestones. | empty state, progress, error path, stored setting | Guide, blank fields | [ProjectDesk.swift](Sources/ProjectDesk.swift#L28)
30 Milestones (GoalDesk) | list, progress | drill down | Choose a goal to track. Add a measurable target and deadline before recording checkpoints. | progress, error path | Guide, blank fields | [GoalDesk.swift](Sources/GoalDesk.swift#L21)
31 Practice (PracticeDesk) | form, picker | Section jumps and bookmark. swipe, drill down, alert | Recall the answer before revealing it. Record whether to repeat the card tomorrow. | error path, stored setting | Guide, blank fields, section commands | [GrowthDesk.swift](Sources/GrowthDesk.swift#L136)
32 Documents (DocumentIndex) | list, progress, picker | search, swipe, import, drill down, review | Index a text copy from Files, choose a collection and search by tag or content. | empty state, progress, error path | Guide | [DocumentIndex.swift](Sources/DocumentIndex.swift#L45)
33 Monitoring (ResearchMonitor) | form, progress, picker | drill down, review, live updates | Enter a public topic, set the frequency and check the next scheduled review. | progress, error path, stored setting | Guide, blank fields | [ResearchMonitor.swift](Sources/ResearchMonitor.swift#L34)
34 Google (GoogleDesk) | list, progress | drill down, alert, live updates | Configure the private backend first. Verify Gmail and Calendar permissions separately. | progress, error path | Guide | [GoogleDesk.swift](Sources/GoogleDesk.swift#L66)
35 Adaptive schedule (AdaptivePlanner) | form, scroll, progress, picker | drill down, alert, async, live updates | Set the planning window and reserve time. Review proposed date changes against available capacity. | progress, error path | Guide | [AdaptivePlanner.swift](Sources/AdaptivePlanner.swift#L19)
36 Evidence notebook (EvidenceDesk) | list, picker | search, drill down | Select a claim, check its source and mark reviewed evidence before preparing a cited report. | error path, stored setting | Guide | [EvidenceDesk.swift](Sources/EvidenceDesk.swift#L86)
37 Bills (BillDesk) | list, picker, navigation | editor sheet, drill down, alert | Add the amount and due date. Record an actual payment only after checking the outstanding balance. | error path, stored setting | Guide | [BillDesk.swift](Sources/BillDesk.swift#L50)
38 Offline recovery (LocalRecovery) | form | import, export, drill down, async, live updates | Verify an encrypted copy before restoring. Store its recovery information separately from the file. | error path | Guide | [LocalRecovery.swift](Sources/LocalRecovery.swift#L161)
39 Saved chats (ConversationArchive) | list, scroll, picker | search, swipe, drill down, review | Open a saved conversation to review past replies. Check chat archiving if conversations are missing. | empty state, error path, stored setting | Guide | [ConversationArchive.swift](Sources/ConversationArchive.swift#L4)
40 Money history (MoneyHistory) | form, chart, progress, picker | Section jumps and bookmark. alert | Select a month and compare limits with spending. Use net worth snapshots to follow changes over time. | progress, error path | Guide, blank fields, section commands | [MoneyHistory.swift](Sources/MoneyHistory.swift#L5)
41 Guided programs (GuidedPractice) | form, scroll, progress, picker | alert, async | Choose a track, name the focus and set a first session before scheduling the program. | explicit accessibility, progress, error path, stored setting | Guide, blank fields | [GuidedPractice.swift](Sources/GuidedPractice.swift#L5)
42 Calendar comparison (CombinedPlanner) | form, progress, picker | editor sheet, share, drill down, live updates | Choose the start and range. Compare Apple and Google calendars before deciding how to resolve overlaps. | progress, error path | Guide, blank fields | [CombinedPlanner.swift](Sources/CombinedPlanner.swift#L80)
43 CSV transactions (LedgerImport) | list, progress, picker | import, review | Choose the CSV, check dates, signs and duplicates, then review the import before saving. | progress, error path | Guide | [LedgerImport.swift](Sources/LedgerImport.swift#L5)
44 Related memories (LocalSemanticSearch) | list, progress | editor sheet | Enter a phrase or idea. Compare related memories locally before changing a note. | empty state, progress | Guide | [MemoryAccess.swift](Sources/MemoryAccess.swift#L76)
45 Graphics (CreativeTools) | scroll, picker | export, drill down | Set a headline and caption. Preview the theme and aspect ratio before exporting PNG. | error path, stored setting | Guide, blank fields | [CreativeTools.swift](Sources/CreativeTools.swift#L17)
46 Saved shortcuts (SavedShortcuts) | form | delete, review | Enter the exact name used in Apple Shortcuts. Review the shortcut in Shortcuts before running it. | error path, stored setting | Guide, blank fields | [CreativeTools.swift](Sources/CreativeTools.swift#L146)
47 Compass Cloud (CloudDesk) | form, picker | drill down, review, async, live updates | Check sign-in and session status before revoking any other devices. | explicit accessibility, stored setting | Guide | [CloudDesk.swift](Sources/CloudDesk.swift#L353)
48 Daily review (ReviewJournal) | form | Section jumps and bookmark. share, drill down | Review today’s priorities and unfinished work. Save the report or export a PDF. | error path, stored setting | Guide, section commands | [ReviewJournal.swift](Sources/ReviewJournal.swift#L34)
49 Daily trends (TrendsDashboard) | form, progress, picker, chart | Section jumps and bookmark. drill down, async, live updates | Choose a review period and inspect a day. Compare cash flow and wellness measurements over the same interval. | explicit accessibility, progress, stored setting | Guide, section commands | [TrendsDashboard.swift](Sources/TrendsDashboard.swift#L44)
50 Friday command center (CommandCenterDesk) | list | Section jumps and bookmark. drill down | Check what needs attention. Save the current review before delegating the next action. | error path, stored setting | Guide, section commands | [CommandCenterDesk.swift](Sources/CommandCenterDesk.swift#L6)
51 Life projects (LifeProjectsDesk) | list | search, drill down | Choose a life area and record type. Fill in the dates and amounts relevant to that record. | Verify in host | Guide | [LifeProjectsDesk.swift](Sources/LifeProjectsDesk.swift#L6)
52 Money and wellness (VitalityDesk) | list | Section jumps and bookmark. drill down | Compare coaching insights with spending and health patterns. Open the underlying log to correct entries. | Verify in host | Guide, section commands | [VitalityDesk.swift](Sources/VitalityDesk.swift#L4)
53 Focus and alerts (NativeAlerts) | scroll | drill down, async | Check notification permission and quiet hours. Schedule a test before relying on an alert. | explicit accessibility | Guide | [NativeAlerts.swift](Sources/NativeAlerts.swift#L88)
54 Day in focus (CompassShowcase) | list, canvas, progress, picker, timeline | Section jumps and bookmark. drill down, async | Inspect your day and open the workspace that needs action. Use Focus and alerts to protect time. | explicit accessibility, progress, stored setting, motion setting | Guide, section commands | [CompassShowcase.swift](Sources/CompassShowcase.swift#L4)
55 Compass code (FridayCodeDesk) | list | Section jumps and bookmark. search, drill down | Find a command or Swift file. Editing a source copy does not recompile the installed app. | Verify in host | Guide, section commands | [FridayCodeDesk.swift](Sources/FridayCodeDesk.swift#L32)
56 Workload (WorkloadDesk) | list, chart, picker | drill down, async, live updates | Set a date window and filter the workload. Inspect a day before moving tasks. | explicit accessibility, stored setting, motion setting | Guide | [FridayMotion.swift](Sources/FridayMotion.swift#L55)
57 Action permissions (FridayAutonomyDesk) | form | Section jumps and bookmark. drill down, review | Review independent actions one at a time. Leave confirmation enabled for changes you want to inspect. | error path, stored setting | Guide, section commands | [FridayAutonomyDesk.swift](Sources/FridayAutonomyDesk.swift#L42)
58 Replies (FridayReplyDesk) | list, picker | live updates | Check linked Gmail headers, choose a conversation and set its follow-up date. | empty state, error path, stored setting | Guide | [FridayReplyDesk.swift](Sources/FridayReplyDesk.swift#L4)
59 Memory audit (FridayMemoryAudit) | form, list, editor, navigation | Section jumps and bookmark. search, editor sheet, review, live updates | Review the memory timeline and compare possible conflicts before keeping a version. | error path, stored setting | Guide, section commands | [FridayMemoryAudit.swift](Sources/FridayMemoryAudit.swift#L4)
60 Workflow recovery (WorkflowRecoveryDesk) | list | Section jumps and bookmark. drill down | Reload encrypted retries. Check the previous outcome before retrying a workflow. | Verify in host | Guide, section commands | [WorkflowRecovery.swift](Sources/WorkflowRecovery.swift#L87)
61 Permissions and diagnostics (PermissionDesk) | form | Section jumps and bookmark. share, drill down, async, live updates | Reload device capabilities. Review the specific denied permission in iPhone Settings. | error path | Guide, section commands | [PermissionDesk.swift](Sources/PermissionDesk.swift#L8)
62 Private AI connection (NativeBackendSettingsScreen) | form, picker | Section jumps and bookmark.  | Enter the HTTPS endpoint and token only in the secure connection controls. Save and test the connection. | error path | Guide, section commands | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1892)
63 Bill outlook (BillOutlook) | list, chart, picker, timeline | live updates | Select an end date, inspect the unpaid amount and clear the filter to see all dates. | explicit accessibility, stored setting, motion setting | Guide | [FridayMotion.swift](Sources/FridayMotion.swift#L147)
64 Storage integrity (StorageAudit) | list, progress | Section jumps and bookmark. drill down, async | Run the read-only scan. Investigate missing records and verify encrypted files before restoring anything. | progress, error path | Guide, section commands | [StorageAudit.swift](Sources/StorageAudit.swift#L4)
65 Offline coach (FridayCoaching) | form | Section jumps and bookmark. drill down, async, live updates | Describe the desired outcome and outline the steps. Review the local coaching suggestion. | error path, stored setting | Guide, blank fields, section commands | [FridayCoaching.swift](Sources/FridayCoaching.swift#L77)
66 Command guide (FridayRegistryGuide) | list, picker | search, hold, drill down | Look up a supported command by area. Review the example and its approval requirements. | stored setting | Guide | [FridayRegistryGuide.swift](Sources/FridayRegistryGuide.swift#L3)
67 Focus sessions (FocusTimerPanel) | picker, timeline | drill down, review | Choose a timer routine and duration, start a session and inspect the statistics afterward. | explicit accessibility, error path, stored setting, motion setting | Guide | [FocusClockPanel.swift](Sources/FocusClockPanel.swift#L4)
68 Activity (NativeActivityCenter) | picker | Inspect in host | Review current activity, inspect interrupted operations and open the history. Confirm the source status before retrying. | explicit accessibility | Guide | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L41)

## Conditional destinations

Screen | Visual structure | Mechanics | Operational plan | Usability evidence | Friday | Source
---|---|---|---|---|---|---
22 Apple Health (NativeHealthScreen) | list, progress | Inspect in host | Select Health categories on your device. Only granted measurements can be read. | progress | Guide | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1713)
23 Apple Watch (NativeWatchScreen) | form | Section jumps and bookmark. review, async | Check the paired watch and choose which counts to share before sending a snapshot. | error path | Guide, section commands | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1828)

## Tabs, editors and nested screens

Screen | Visual structure | Mechanics | Operational plan | Usability evidence | Friday | Source
---|---|---|---|---|---|---
 Account security (AccountSecurity) | list, progress | share, drill down, review, async, live updates | Check connected accounts → Local privacy and storage → Offline backup and recovery → Owner account | progress, error path | Guide | [AccountSecurity.swift](Sources/AccountSecurity.swift#L24)
 New goal (AddGoalSheet) | scroll, navigation | share | Outcome → Goal → Why does this matter? → Cancel | error path | Guide, blank fields | [RootView.swift](Sources/RootView.swift#L856)
 Save memory (AddNativeMemorySheet) | scroll, editor, navigation | Inspect in host | Memory → Memory title → What should Compass remember? → Cancel | explicit accessibility, error path | Guide, blank fields | [NativeMemoryViews.swift](Sources/NativeMemoryViews.swift#L82)
 Add Task Sheet (AddTaskSheet) | scroll, picker, navigation | Inspect in host | What needs doing? → In an hour → Tomorrow → Due date | error path | Guide, blank fields | [RootView.swift](Sources/RootView.swift#L684)
 New reminder (AlertEditor) | form, picker | Section jumps and bookmark. drill down | On this iPhone → What should Compass remind you about? → First alert → Open when tapped | explicit accessibility, error path, stored setting | Guide, section commands | [NativeAlerts.swift](Sources/NativeAlerts.swift#L184)
 Alert history (AlertHistory) | list | search, review | Mark all read → Clear history → Unread | empty state, stored setting | Guide | [NativeAlerts.swift](Sources/NativeAlerts.swift#L267)
 Schedules (AlertSchedule) | list, picker | Section jumps and bookmark.  | Show schedules → Reminders and snoozes → Cancel schedule → Upcoming on this device | Verify in host | Guide, section commands | [NativeAlerts.swift](Sources/NativeAlerts.swift#L241)
 Alert series (AlertSeries) | form, scroll, picker | Section jumps and bookmark. async | Local alerts → Reminder → First → Review dates | explicit accessibility, error path | Guide, blank fields, section commands | [AlertSeries.swift](Sources/AlertSeries.swift#L4)
 Alert settings (AlertSettings) | form, gauge, picker | Section jumps and bookmark. drill down | Local delivery → Choose automatic alerts → Include private details in notifications → Notification sound | Verify in host | Guide, section commands | [NativeAlerts.swift](Sources/NativeAlerts.swift#L298)
 Alert sources (AlertSourcesPanel) | form, progress, picker | Section jumps and bookmark. drill down, async, live updates | Tasks → Money → Review spending limits → Daily briefings | progress, error path | Guide, section commands | [AlertSources.swift](Sources/AlertSources.swift#L175)
 Appearance Studio (AppearanceStudio) | list, progress, picker | import, export, share, drill down, review, async, live updates | Friday appearance → Agent identities → Retry → Use global style | progress, error path | Host context | [AppearanceStudio.swift](Sources/AppearanceStudio.swift#L20)
 Task links (AppleLinkDesk) | Host layout | review, async | Reload protected links → On this iPhone → Sync linked completions → Check and sync now | error path | Host context | [AppleRemindersSection.swift](Sources/AppleRemindersSection.swift#L129)
 Remote check-ins (ApplePushPanel) | form, picker | review | Apple push check-in → Register with Apple → Check-in → Schedule check-in | error path | Guide | [NativeAlerts.swift](Sources/NativeAlerts.swift#L35)
 Apple Reminders (AppleReminderEditor) | picker, navigation | review | Details → Title → Notes → List | Verify in host | Host context | [AppleReminderEditor.swift](Sources/AppleReminderEditor.swift#L54)
 Assistant (AssistantScreen) | form, list, scroll, progress, picker, navigation | hold, editor sheet, share, drill down, async, live updates, haptics | Close → Done → Command center → Offline coaching | explicit accessibility, progress, error path, stored setting, motion setting | Guide | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L46)
 Manage schedules (AutomationControls) | list, scroll, progress, picker | search, editor sheet, share, review, async, live updates | Queue → Status → Only jobs with unread matches → Refresh queue | explicit accessibility, progress, error path, stored setting | Guide | [AutomationControls.swift](Sources/AutomationControls.swift#L3)
 Balances and savings (BalanceDesk) | chart, progress, picker | drill down | Tracked net worth → Cash flow and spending → New record • USD → Record | progress | Host context | [BalanceDesk.swift](Sources/BalanceDesk.swift#L5)
 Bank reconciliation (BankDesk) | list, progress, picker | search, drill down, alert, review, async, live updates | Read-only Plaid access → Check service and load cached transactions → Authorize a bank in Plaid → Sync linked accounts | progress, error path, stored setting | Guide | [BankDesk.swift](Sources/BankDesk.swift#L21)
 Bill Form (BillForm) | form, picker | Inspect in host | Bill name → Category → Frequency → Paid on | error path | Guide, blank fields | [BillDesk.swift](Sources/BillDesk.swift#L118)
 Bill reminders (BillReview) | form, picker | Section jumps and bookmark.  | New bill → Bill name → Due → Save bill task | error path | Guide, blank fields, section commands | [FinanceReview.swift](Sources/FinanceReview.swift#L233)
 Boxing (BoxingPlan) | form, progress, picker, timeline | drill down, live updates | Technique → Focus → Foreground timer → Pause | progress, stored setting | Guide | [HealthCoach.swift](Sources/HealthCoach.swift#L217)
 Calculation Sheet (CalculationSheet) | scroll | share | Clear inputs | Verify in host | Guide, blank fields | [ToolLibrary.swift](Sources/ToolLibrary.swift#L184)
 Meeting actions (CalendarFollowUp) | form, picker | Inspect in host | Plan → Action → Add Compass task → Add to default Apple Reminders list | error path | Guide, blank fields | [CombinedPlanner.swift](Sources/CombinedPlanner.swift#L317)
 Move event (CalendarMove) | picker, navigation | review, live updates | Start → End → Check conflicts → Cancel | error path | Host context | [CalendarEditor.swift](Sources/CalendarEditor.swift#L39)
 Plan overdue tasks (CapacityPlanner) | form, progress | review, live updates | Review proposed dates → Apply reviewed dates → Move reviewed tasks | progress, error path | Guide | [CapacityPlanner.swift](Sources/CapacityPlanner.swift#L5)
 Cash flow (CashFlowHistory) | chart, picker | live updates | Period → Period containing → Clear selection •  | Verify in host | Host context | [BalanceDesk.swift](Sources/BalanceDesk.swift#L125)
 Cash outlook (CashOutlook) | form, picker | Section jumps and bookmark. drill down | Model a change → Days → Reserve from new income (USD) → Monthly take-home change (USD) | explicit accessibility, stored setting | Guide, blank fields, section commands | [CashOutlook.swift](Sources/CashOutlook.swift#L4)
 Cash planning (CashPlanner) | form, chart, picker | Section jumps and bookmark. share, drill down | Savings and recurring costs → 90-day forecast • USD → Cash available now → Take-home pay per deposit | error path | Guide, blank fields, section commands | [CashPlanner.swift](Sources/CashPlanner.swift#L47)
 Recorded cash flow (CashWindow) | list, chart, picker | Inspect in host | Range | stored setting | Guide | [CapacityPlanner.swift](Sources/CapacityPlanner.swift#L94)
 Friday appearance (CinemaStudio) | picker | import, export, review | Looks → Choose a preset → New look name → Save a copy | explicit accessibility, stored setting | Host context | [CinemaStudio.swift](Sources/CinemaStudio.swift#L41)
 Connections (ConnectionCommandCenter) | progress | search, share, drill down, review, async | Integration library → Latest check failed → Private diagnostics → Resume previously authorized sync | progress, stored setting | Host context | [ConnectionCommandCenter.swift](Sources/ConnectionCommandCenter.swift#L5)
 Connection Detail (ConnectionDetail) | Host layout | drill down | Verification → Check access or repair with Friday → Recorded checks → Google consent and revocation | Verify in host | Host context | [ConnectionCommandCenter.swift](Sources/ConnectionCommandCenter.swift#L124)
 Recall a chat (ConversationRecall) | form, list, editor, progress, navigation | search, editor sheet | Collect passages → Add passage → Cancel → Review | progress | Guide | [ConversationArchive.swift](Sources/ConversationArchive.swift#L62)
 Credit (CreditLog) | form, gauge, picker | swipe, review | Manual scores • saved in Daily log → Score 300–850 → Source and scoring model → Date | error path | Guide, blank fields | [CreditLog.swift](Sources/CreditLog.swift#L4)
 Mission briefing (CrewComposer) | picker | Inspect in host | Start from a Friday briefing → Objective → Suggest a team from the objective → Read sequence • up to eight agents | Verify in host | Host context | [MissionControl.swift](Sources/MissionControl.swift#L241)
 Evidence review (CrewConsult) | progress, navigation | Inspect in host | Question for the team → Ask about a finding or challenge a conclusion → Choose a verified source → Cancel active request | progress | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L468)
 Authority and resources (CrewControls) | Host layout | Inspect in host | Resource budget → Permit reviewed AI prompts → Require approval for every recurrence → Allow local steps during routine refresh | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L404)
 Agent Directory (CrewDirectory) | Host layout | search, drill down | Create from an approved template | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L27)
 Collective memory (CrewMemory) | Host layout | search, swipe, review | Confirmed guidance → Save guidance → Remove | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L348)
 Performance (CrewMetrics) | chart | Inspect in host | Check CrewMetrics in its host and return without losing state. | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L374)
 Disclosure review (CrewProfile) | progress, navigation | hold, drill down, review | Private notes and conversation → Use as a correction → Remove → Read aloud | progress, error path | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L125)
 Meetings and reports (CrewReports) | Host layout | search, drill down | Prepare team briefing → Scheduled briefings | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L334)
 Mission review (CrewReview) | picker | share, drill down, review | Reassign for review → Control → Reopen as a new review → Change objective, team or priority | Verify in host | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L239)
 Agent Studio (CrewStudio) | picker | review, live updates | Template → Require approval for every recurrence → Name → Style | explicit accessibility | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L52)
 Debt comparison (DebtComparison) | form, progress | Section jumps and bookmark. delete, live updates | Share of balance → Scenario • temporary → Debt name → Balance USD | progress | Guide, blank fields, section commands | [FinanceReview.swift](Sources/FinanceReview.swift#L132)
 Decision assistant (DecisionReview) | form, gauge | Section jumps and bookmark. drill down | Review before spending → Manage bills → Next 12 unfinished tasks → Review progress and reschedule | Verify in host | Guide, blank fields, section commands | [ReviewTools.swift](Sources/ReviewTools.swift#L247)
 Edit Paragraph (EditParagraph) | form, picker | delete | Alignment preview  → Alignment → Add text segment → Save | explicit accessibility | Guide | [ParagraphList.swift](Sources/ParagraphList.swift#L34)
 Review source (EvidenceEditor) | scroll, picker | Inspect in host | Check the original → Evidence note → Claim to investigate → Relevant passage, location and caveats | error path | Guide | [EvidenceDesk.swift](Sources/EvidenceDesk.swift#L22)
 Inspect sources (EvidenceForm) | form, progress, picker | Section jumps and bookmark.  | Sources I inspected → My assessment → Claim → Verdict | progress, error path | Guide, section commands | [ReviewTools.swift](Sources/ReviewTools.swift#L199)
 Evidence report (EvidenceReport) | form, progress | share | Optional connected analysis → Send to configured AI | progress, error path | Guide | [EvidenceDesk.swift](Sources/EvidenceDesk.swift#L157)
 Finance review (FinanceReview) | list, chart, picker | Section jumps and bookmark. drill down | Weekly measure → 7 or 30 day cash flow → Payday forecast and savings scenarios → Monthly budget | Verify in host | Guide, section commands | [FinanceReview.swift](Sources/FinanceReview.swift#L11)
 Arrival calculator (FlightClock) | scroll, picker | Inspect in host | Departure → Origin → Departure at origin → Reverse route | stored setting | Guide | [FieldTools.swift](Sources/FieldTools.swift#L92)
 Focus history (FocusClockStats) | list, chart | Section jumps and bookmark. review | Focus time today → Today → Recent rounds → Clear focus history | explicit accessibility | Guide, section commands | [FocusClockPanel.swift](Sources/FocusClockPanel.swift#L133)
 Follow-up (FollowUpEditor) | scroll, picker | Inspect in host | Next action → Specific next action → Due → Save task | explicit accessibility, error path | Guide | [ReviewJournal.swift](Sources/ReviewJournal.swift#L119)
 Listen to alerts (FridayAlertReader) | list, progress, picker | Inspect in host | Reading alerts → Compass alerts → Category → Read first ten aloud | explicit accessibility, progress, error path, stored setting | Guide | [FridayAlertReader.swift](Sources/FridayAlertReader.swift#L3)
 Day and projects (FridayDayDesk) | form, picker | Section jumps and bookmark. async, live updates | Day plan → Start → Finish → Include Google busy times | error path, stored setting | Guide, blank fields, section commands | [FridayDayDesk.swift](Sources/FridayDayDesk.swift#L5)
 Decisions (FridayDecisionDesk) | form | Section jumps and bookmark. drill down, live updates | Decision → Objective → Constraints and instructions → Give risk extra weight | error path, stored setting | Guide, section commands | [FridayReasoning.swift](Sources/FridayReasoning.swift#L30)
 Follow-ups (FridayFollowUps) | form, scroll, picker | Section jumps and bookmark.  | New tracker → Type → Person, message, date or task → Follow up | error path | Guide, blank fields, section commands | [CommandCenterDesk.swift](Sources/CommandCenterDesk.swift#L174)
 Start Friday (FridayLaunchSettings) | form | Section jumps and bookmark.  | Start a conversation → Listen again after each reply → Without opening the app → Allow authenticated quick requests | stored setting | Guide, section commands | [FridayAccess.swift](Sources/FridayAccess.swift#L111)
 People and history (FridayMemoryDesk) | list | Section jumps and bookmark. search, drill down | People → Name → Relationship → Details to remember | error path, stored setting | Guide, blank fields, section commands | [FridayReasoning.swift](Sources/FridayReasoning.swift#L127)
 Friday Memory Links (FridayMemoryLinks) | list | Section jumps and bookmark. async | Related by meaning → Related by shared words | Verify in host | Guide, section commands | [FridayReasoning.swift](Sources/FridayReasoning.swift#L211)
 Living Intelligence (FridayPreferences) | form, scroll, picker | Section jumps and bookmark. drill down, live updates | Living Intelligence → Show Friday → App animations → Friday appearance and presets | explicit accessibility, stored setting, motion setting | Guide, section commands | [FridayPreferences.swift](Sources/FridayPreferences.swift#L153)
 Friday (FridayQuickPanel) | list, navigation | drill down | Presentation → Reopen last dialogue → Appearance Studio → Life review | stored setting | Guide | [FridayPreferences.swift](Sources/FridayPreferences.swift#L79)
 Editor checks (FridaySimulatorCheck) | navigation | drill down, async | Travel checklist → Time zones → Check-in → Connection checks | explicit accessibility, error path, stored setting | Host context | [FridaySimulatorCheck.swift](Sources/FridaySimulatorCheck.swift#L119)
 Time audit (FridayTimeAudit) | form, picker | Section jumps and bookmark. drill down | Record time → Type → Activity or task title → Log session | error path, stored setting | Guide, blank fields, section commands | [FridayDayDesk.swift](Sources/FridayDayDesk.swift#L187)
 Goal details (GoalEditor) | form, chart, progress, picker | Section jumps and bookmark. async | Measurement → Details → Target units → Completed units | progress, error path | Guide, blank fields, section commands | [GoalDesk.swift](Sources/GoalDesk.swift#L63)
 Linked Gmail (GoogleCompose) | list, scroll, progress, picker, navigation | editor sheet, live updates | New Gmail draft → One recipient → Choose email address → Subject | progress, error path | Guide, blank fields | [GoogleDesk.swift](Sources/GoogleDesk.swift#L296)
 Resolve overlaps (GoogleConflictDesk) | list, progress | alert, live updates | Overlapping events → Include Apple conflicts → Find conflicts → Review  | progress, error path | Guide | [GoogleConflictDesk.swift](Sources/GoogleConflictDesk.swift#L4)
 Google Consent View (GoogleConsentView) | scroll, progress | review, async, live updates | Connection steps → 1 · Private server → Check connection → 2 · Google access | explicit accessibility, progress, error path | Guide | [GoogleConsentView.swift](Sources/GoogleConsentView.swift#L4)
 Google event (GoogleEventEditor) | scroll, progress, picker | alert, live updates | Google Calendar → Event title → All day → Starts | progress, error path, stored setting | Guide, blank fields | [GoogleDesk.swift](Sources/GoogleDesk.swift#L180)
 Health import (HealthXMLImport) | list, progress | import, review | Apple Health XML → Choose XML file → Review import → Discard preview | progress, error path | Guide | [HealthXMLImport.swift](Sources/HealthXMLImport.swift#L126)
 Home (HomeScreen) | chart, scroll, grid, navigation | editor sheet, drill down | Daily briefing → Day in focus → Focus and alerts → Workload by date | explicit accessibility, stored setting | Host context | [RootView.swift](Sources/RootView.swift#L267)
 Indexed Document View (IndexedDocumentView) | list, scroll, progress | export, share | Local tags, comma separated → Save local tags → Print → Export text as PDF | progress, error path | Guide, blank fields | [DocumentIndex.swift](Sources/DocumentIndex.swift#L205)
 All workspaces (LifeDirectory) | navigation | search, editor sheet, drill down | Planner → All workspaces → Favorites → Recent | explicit accessibility, empty state, stored setting | Guide | [NativeDestinations.swift](Sources/NativeDestinations.swift#L89)
 Discovery (LifeDiscovery) | form, progress | Section jumps and bookmark. drill down, review, live updates | Discover public sources → Public topic or role → Area or extra keywords → Budget in USD | progress, error path, stored setting | Guide, blank fields, section commands | [LifeDiscovery.swift](Sources/LifeDiscovery.swift#L29)
 Life Edit (LifeEdit) | form, scroll, progress, picker | editor sheet, import, export, share, review, live updates | No source linked → Details → Focus on unfinished details → Source • https:// | explicit accessibility, progress, error path, stored setting | Guide, blank fields | [LifeProjectsDesk.swift](Sources/LifeProjectsDesk.swift#L252)
 Ask Friday (LifeFill) | picker, navigation | editor sheet, live updates | Ask Friday to Fill This → Proposed answer → Amount in USD → Frequency | Verify in host | Host context | [LifeApplication.swift](Sources/LifeApplication.swift#L48)
 Fill with Friday (LifeProjectFill) | picker, navigation | hold, editor sheet | Ask Friday to Fill This → Undo draft fill → Paste lines such as Title: My plan → Read pasted fields | error path | Host context | [LifeProjectFill.swift](Sources/LifeProjectFill.swift#L3)
 Life review (LifePulseDesk) | chart, progress, picker, timeline | drill down, async | Next move → Plan the next hour → Review dependencies and permissions → Goal milestones | progress, error path, stored setting | Guide | [LifePulseDesk.swift](Sources/LifePulseDesk.swift#L61)
 Friday Life Setup (LifeSetup) | scroll, progress | drill down, review, live updates | Retry secure storage → Open Live Editor → Pause → Done | explicit accessibility, progress, error path, stored setting | Guide | [LifeSetup.swift](Sources/LifeSetup.swift#L24)
 Life Workspace (LifeWorkspace) | list, scroll, picker, navigation | search, editor sheet, share, drill down, live updates | New record → Show → Tools → Recurring check-ins | explicit accessibility | Guide | [LifeProjectsDesk.swift](Sources/LifeProjectsDesk.swift#L59)
 Repair with Friday (LiveAccess) | list, scroll, progress | share, drill down, async, live updates | Retry → Repair with Friday → Server and model settings → Review server connection | progress, error path | Guide | [LiveAccess.swift](Sources/LiveAccess.swift#L3)
 Local privacy (LocalPrivacyDesk) | form, picker | Section jumps and bookmark. drill down, review | Friday on this device → Use local commands only → Archive new messages → Continue listening after replies | error path, stored setting | Guide, section commands | [AccountSecurity.swift](Sources/AccountSecurity.swift#L186)
 Location reminders (LocationReminders) | form, progress, picker | alert, review, async | Allow location while using Compass → Request temporary precision → Allow notifications → Open iPhone settings | explicit accessibility, progress, error path, stored setting | Guide, blank fields | [LocationReminders.swift](Sources/LocationReminders.swift#L79)
 Follow up (MailFollowUp) | form, scroll, picker | editor sheet, drill down, async, live updates | On-device review → Use  → Draft a reply in Apple Mail → Follow-up title | error path | Guide, blank fields | [MailFollowUp.swift](Sources/MailFollowUp.swift#L5)
 Nutrition (MealPlanner) | form, scroll | Section jumps and bookmark.  | Daily targets → Log actual intake → Meal or snack → Protein grams | explicit accessibility, error path, stored setting | Guide, blank fields, section commands | [HealthCoach.swift](Sources/HealthCoach.swift#L124)
 AI memory access (MemoryAccess) | list, progress, picker | search | New permissions last → Remove all permissions | progress, stored setting | Guide | [MemoryAccess.swift](Sources/MemoryAccess.swift#L24)
 Memory organizer (MemoryLearning) | list, picker | search, editor sheet, drill down | Reset filters → Learn from saved chats → On this device → Show | stored setting | Guide | [MemoryLearning.swift](Sources/MemoryLearning.swift#L27)
 Memory Policy Editor (MemoryPolicyEditor) | scroll, picker, navigation | Inspect in host | Topic → Pin above recent notes → Keep out of AI memory requests → Move to archive | error path, stored setting | Guide | [MemoryLearning.swift](Sources/MemoryLearning.swift#L93)
 Memory review (MemoryReview) | form | review | Undo last merge → Existing notes → Use only this text → Merged text | error path | Guide | [GoldAtlas.swift](Sources/GoldAtlas.swift#L177)
 Mission tasks (MissionTaskBuilder) | scroll, editor, progress | Inspect in host | Save linked tasks in Planner → Edit proposal → Choose report lines → Task titles | explicit accessibility, progress, error path | Guide | [RemoteMission.swift](Sources/RemoteMission.swift#L432)
 Monitor rule (MonitorRuleEditor) | scroll, progress, picker, navigation | review, live updates | When results arrive → Flag results → Public phrase only → Pause recurring job after a match | progress, error path | Guide | [MonitorRules.swift](Sources/MonitorRules.swift#L31)
 Plan ahead (MonthPlan) | list, progress, grid, picker | search, editor sheet, drill down, async, live updates | Period → Previous period → Jump to date → Next period | explicit accessibility, progress, error path, stored setting | Guide | [MonthPlan.swift](Sources/MonthPlan.swift#L6)
 Monthly budget (MonthlyBudget) | form, chart, progress, picker | Section jumps and bookmark. drill down, live updates | Manage spending alerts → Monthly spending limit • this device → New limit in USD → Save limit | progress, error path, stored setting | Guide, blank fields, section commands | [MonthlyBudget.swift](Sources/MonthlyBudget.swift#L5)
 Daily check-in (MoodEntry) | gauge, scroll | Inspect in host | What matters right now? → Save check-in | explicit accessibility, error path | Guide | [LifeModules.swift](Sources/LifeModules.swift#L39)
 Search (MoreScreen) | navigation | Inspect in host | Check MoreScreen in its host and return without losing state. | Verify in host | Guide | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1572)
 Daily briefing (NativeDailyBriefingScreen) | list, gauge | Section jumps and bookmark.  | Daily progress → Suggested priorities | Verify in host | Guide, section commands | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1963)
 Replace in place (PDFLineEditor) | scroll, editor, picker, navigation | live updates | Original selection → Replacement text → Alignment → Match available source font | explicit accessibility, error path | Guide | [PDFLineEditor.swift](Sources/PDFLineEditor.swift#L159)
 PDF markup (PDFMarkupDesk) | editor, progress, picker | editor sheet, import, export, review, live updates | Open PDF → Undo → Save copy → Find text | explicit accessibility, empty state, progress, error path | Guide, blank fields | [PDFMarkupDesk.swift](Sources/PDFMarkupDesk.swift#L16)
 Edit page text (PDFTextEditor) | scroll, editor, navigation | editor sheet | Page contents → Find and replace → Find exact text → Replace with | explicit accessibility, stored setting | Guide, blank fields | [PDFTextEditor.swift](Sources/PDFTextEditor.swift#L4)
 Packing list (PackingTool) | scroll, progress, picker | share, drill down | Trip name → Departure → Include photography kit → Extra items, one per line | explicit accessibility, progress, error path, stored setting | Guide, blank fields | [FieldTools.swift](Sources/FieldTools.swift#L28)
 Apple Watch options (PersonalAppleDesk) | list | Section jumps and bookmark. drill down | Mirror iPhone alerts → Test in 10 seconds → I received the test on my Watch → Clear confirmation | explicit accessibility, stored setting | Guide, section commands | [PersonalAppleDesk.swift](Sources/PersonalAppleDesk.swift#L6)
 Photo editor (PhotoAdjustments) | scroll, progress, picker | export, share, async, live updates | Edited photo preview → Editing tools → Center crop → Mirror horizontally | explicit accessibility, progress, error path | Guide | [MediaDesk.swift](Sources/MediaDesk.swift#L162)
 Photo review (PhotoReview) | scroll, picker | review, async, live updates | Visual question → Reduced image for review → Question → Review and send | explicit accessibility, error path | Guide | [CreativeTools.swift](Sources/CreativeTools.swift#L68)
 Planner (PlannerScreen) | list, picker, navigation | swipe, editor sheet, drill down, review | Show → Focus and alerts → Week and month planner → Review priorities and progress | explicit accessibility, empty state, error path, stored setting | Guide | [RootView.swift](Sources/RootView.swift#L484)
 Practice lab (PracticeLab) | form, chart | Section jumps and bookmark. share | Next seven days → Extra practice • missed cards → Recalled → Missed | error path | Guide, section commands | [GuidedPractice.swift](Sources/GuidedPractice.swift#L137)
 Friday (PresenceStage) | scroll, picker, navigation | drag, share | Listening → Share Friday’s reply → Speak to Friday → Return and reply | explicit accessibility, stored setting, motion setting | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L119)
 Apply your answers (ProfileActions) | list, progress | drill down | Review memory privacy | progress | Guide | [ProfileActions.swift](Sources/ProfileActions.swift#L4)
 Personalize (ProfileApplication) | form, picker | review, async, live updates | Saved answer → Choose a destination → Use for → Review change | error path | Guide, blank fields | [ProfileActions.swift](Sources/ProfileActions.swift#L34)
 Profile (ProfileDestination) | navigation | editor sheet, drill down | Personal information → Friday Life Setup → Inbox → Activity and approvals | explicit accessibility | Host context | [NativeDestinations.swift](Sources/NativeDestinations.swift#L228)
 Project 365 (Project365Desk) | form, chart, progress, picker, navigation | Section jumps and bookmark. editor sheet, share, drill down, live updates | Your year → Retry workout recovery → Training focus → Gentle volume | progress, stored setting | Guide, section commands | [Project365Desk.swift](Sources/Project365Desk.swift#L5)
 Project365Session (Project365Session) | form, scroll, progress, picker, timeline | delete, review, live updates | Take a recovery day → Session clock → Use elapsed minutes → Movement | explicit accessibility, progress, error path | Guide | [Project365Desk.swift](Sources/Project365Desk.swift#L136)
 Project Detail (ProjectDetail) | form, progress, picker | swipe, share | All steps finished → Project name → Add to checklist → Remove | progress, error path | Guide, blank fields | [ProjectDesk.swift](Sources/ProjectDesk.swift#L88)
 Personal records (RecordFinder) | list | search, editor sheet | Local matches → Clear search → Include completed → Search memory text | Verify in host | Guide | [WorkspaceGrid.swift](Sources/WorkspaceGrid.swift#L365)
 Remembered access (RememberedAccess) | list | drill down, live updates | This iPhone → Apple permissions and diagnostics → Sign-ins → Live account checks | stored setting | Guide | [RememberedAccess.swift](Sources/RememberedAccess.swift#L3)
 AI mission (RemoteMission) | form, progress | share, drill down, review, live updates | Output not saved → Retry local save only → Stop mission → Mission complete | progress, error path, stored setting | Guide | [RemoteMission.swift](Sources/RemoteMission.swift#L33)
 Review tools (ReviewTools) | scroll | drill down | Check ReviewTools in its host and return without losing state. | Verify in host | Guide | [ReviewTools.swift](Sources/ReviewTools.swift#L4)
 Reviewed learning (ReviewedLearning) | form, picker | Section jumps and bookmark. review | Review saved conversations → Find a conversation → Draft recap of last five requests → Review •  | error path | Guide, blank fields, section commands | [MemoryLearning.swift](Sources/MemoryLearning.swift#L150)
 Root View (RootView) | scroll, navigation | async, live updates | Dismiss → Done | explicit accessibility, error path | Host context | [RootView.swift](Sources/RootView.swift#L5)
 Requirements (RoutineRequirementEditor) | form, navigation | async | Clear both requirements → Save and check requirements → Cancel | Verify in host | Guide | [RoutineDesk.swift](Sources/RoutineDesk.swift#L280)
 Routine Review (RoutineReview) | form, scroll | Section jumps and bookmark. review, async | Dates under review → Next 14 days • nominal schedule → Create displayed occurrences → Automatic runs while active | explicit accessibility, error path | Guide, section commands | [RoutineReview.swift](Sources/RoutineReview.swift#L4)
 Run rules (RoutineRules) | form, picker | review | Generated tasks → High priority → Linked goal → Check conditions without running | error path, stored setting | Guide | [RoutineRules.swift](Sources/RoutineRules.swift#L76)
 Savings scenarios (SavingScenarios) | form, gauge | Section jumps and bookmark.  | Sinking fund • USD → Future cost → USD → Weekly deposit | Verify in host | Guide, blank fields, section commands | [CashPlanner.swift](Sources/CashPlanner.swift#L182)
 Sealed notes (SealedNotebook) | form | Section jumps and bookmark. swipe, review, live updates | Hide text → Encrypted with your recovery key → Private note → Seal note | error path | Guide, section commands | [SealedNotebook.swift](Sources/SealedNotebook.swift#L5)
 Research jobs (ServerResearchDesk) | form, progress, picker | drill down, review, live updates | Manage agents and research schedules → Public research → Source → Public HTTPS address | progress, error path, stored setting | Guide, blank fields | [Connected.swift](Sources/Connected.swift#L123)
 Settings (SettingsScreen) | list, navigation | drill down | Friday → Friday Life Setup → Startup & Verification → Living Intelligence settings | explicit accessibility, stored setting, motion setting | Guide | [RootView.swift](Sources/RootView.swift#L903)
 Smoking (SmokingPlan) | form, progress | Section jumps and bookmark. drill down | Check-in → Record sessions → Use logged count as baseline → Your weekly reduction plan | progress, stored setting | Guide, section commands | [HealthCoach.swift](Sources/HealthCoach.swift#L180)
 Find and replace (SourceEditor) | scroll, editor, navigation | editor sheet, export, review, async, live updates | Test phrase → Preview → Options → Find and replace | explicit accessibility, error path | Guide | [FridayCodeDesk.swift](Sources/FridayCodeDesk.swift#L59)
 Evidence review (SourceReview) | list | Section jumps and bookmark. drill down | Find a report → Reports with links → Research → My assessments | Verify in host | Guide, section commands | [ReviewTools.swift](Sources/ReviewTools.swift#L155)
 Sport (SportCoach) | form | Section jumps and bookmark. share, drill down | Interval builder → Session load • latest 12 rated sessions → Record effort → Even pace split sheet | explicit accessibility, stored setting | Guide, section commands | [SportCoach.swift](Sources/SportCoach.swift#L4)
 Crash and stability (StabilityDesk) | progress, picker | share, drill down, async, live updates | Recovery • pause optional services → Pause  → System checks → Quick • command routing and dialogue | progress | Host context | [StabilityDesk.swift](Sources/StabilityDesk.swift#L68)
 Task settings (TaskPlanEditor) | form, progress, picker | Inspect in host | Goal → Clear all → Priority → Repeat | progress, error path | Guide | [ProgressDesk.swift](Sources/ProgressDesk.swift#L285)
 Startup & Verification (TechnicalVerification) | progress, picker | search, drill down, review, async | Build  → Next steps → Review failure •  → Resume •  | explicit accessibility, progress | Host context | [VerificationCenter.swift](Sources/VerificationCenter.swift#L299)
 Writing statistics (TextMetrics) | scroll, editor | share, async | Writing sample → Clear text | explicit accessibility, stored setting | Guide | [ToolLibrary.swift](Sources/ToolLibrary.swift#L228)
 Training (TrainingReview) | form, gauge, picker | Section jumps and bookmark.  | Record completed training → Log session → Seven-day training draft → Start | error path, stored setting | Guide, blank fields, section commands | [ReviewTools.swift](Sources/ReviewTools.swift#L34)
 Directions (TravelTool) | scroll, picker | share | Current location → Destination → Travel mode | explicit accessibility, stored setting | Guide, blank fields | [ToolLibrary.swift](Sources/ToolLibrary.swift#L284)
 Trend Details (TrendDetails) | list | share, async | Check TrendDetails in its host and return without losing state. | explicit accessibility | Guide | [TrendsDashboard.swift](Sources/TrendsDashboard.swift#L196)
 Conflict copies (VaultCheckpoints) | list | review, live updates | Opened → On this device → Previous recovery key (optional) → Look up conflict copies | error path | Guide | [VaultReviewViews.swift](Sources/VaultReviewViews.swift#L119)
 Startup & Verification (VerificationCenter) | picker | search, drill down, async | Friday’s guide → Revisit deferred steps → Reload checklist → Start a new session | explicit accessibility | Host context | [GuidedWalkthrough.swift](Sources/GuidedWalkthrough.swift#L3)
 Verification (VerificationDetail) | scroll, picker, navigation | editor sheet, drill down, live updates | Pass → Fail → Blocked → Next test | explicit accessibility | Host context | [VerificationCenter.swift](Sources/VerificationCenter.swift#L442)
 Verification Export (VerificationExport) | scroll, progress, picker, navigation | export, share, async | Copy text → Save → Previous → Next | progress | Host context | [VerificationExport.swift](Sources/VerificationExport.swift#L107)
 Spending plan (VitalBudget) | form, progress, picker | drill down, async | Current budgets → Recorded spending reached at least 90% of a limit. → Update limits → Allow background spending checks | progress, error path, stored setting | Guide, blank fields | [VitalBudget.swift](Sources/VitalBudget.swift#L5)
 Progress coach (VitalCoach) | form | Section jumps and bookmark. drill down, review, live updates | On-device monitoring → Watch expenses, income, bills and savings → Watch goal pace and deadlines → Adjust my improvement plan | stored setting | Guide, section commands | [VitalCoach.swift](Sources/VitalCoach.swift#L6)
 Savings and splits (VitalGoals) | form, progress, picker | Section jumps and bookmark.  | Plan → Goal, trip or shared purchase name → Savings deadline → Save target | progress | Guide, blank fields, section commands | [VitalBudget.swift](Sources/VitalBudget.swift#L168)
 Habit costs (VitalHabits) | form, scroll, picker | drill down | Smoking → Log a habit or smoking episode → Activity → Trigger or situation | explicit accessibility | Guide, blank fields | [VitalMind.swift](Sources/VitalMind.swift#L147)
 Banks and files (VitalLedger) | list, picker | Section jumps and bookmark. import, export, drill down | Connect Chime → Open secure bank linking → Import statement CSV → Excel ledger | error path | Guide, section commands | [VitalLedger.swift](Sources/VitalLedger.swift#L5)
 Meal planner (VitalMeals) | form, picker | drill down | Available ingredients → Choose a recipe portion → Ingredient and amount per portion → Add to pantry | stored setting | Guide, blank fields | [VitalMeals.swift](Sources/VitalMeals.swift#L4)
 Mood patterns (VitalMind) | form, scroll | Section jumps and bookmark. drill down | Check in → Situation or emotional trigger → Optional journal reflection → Save mood and reflection | explicit accessibility | Guide, blank fields, section commands | [VitalMind.swift](Sources/VitalMind.swift#L4)
 Behavior patterns (VitalPatterns) | form, chart, picker | drill down | Days → Emotional triggers and reflection → Habit patterns → Mood over recorded days | Verify in host | Guide | [VitalCoach.swift](Sources/VitalCoach.swift#L172)
 Take a pause (VitalPause) | form, progress | Section jumps and bookmark. async, live updates | One minute of breathing → Grounding → Start over | explicit accessibility, progress, motion setting | Guide, section commands | [VitalMind.swift](Sources/VitalMind.swift#L86)
 Spending review (VitalSignals) | form | Section jumps and bookmark.  | Compare 28 days with the prior 28 → Treat as essential → Excluded descriptions → Monitor  | stored setting | Guide, section commands | [VitalCoach.swift](Sources/VitalCoach.swift#L135)
 Training (VitalTraining) | form, chart, progress, picker | share, drill down | Performance summary → Share performance report → Build a training plan → Review Apple Watch workouts | progress | Guide, blank fields | [VitalTraining.swift](Sources/VitalTraining.swift#L5)
 Wellness (WellnessHistory) | form, chart, progress, picker | Section jumps and bookmark. review, live updates | Daily summary → Review date → Weight • pounds → Weight in lb | progress, error path, stored setting | Guide, section commands | [WellnessHistory.swift](Sources/WellnessHistory.swift#L5)
 Document automation (WordAutomation) | form, progress | live updates | Reusable formatting → Convert # through ###### prefixes to headings → Style headings in navy → Repeat table headers and stripe rows | progress, error path, stored setting | Guide | [WordAutomation.swift](Sources/WordAutomation.swift#L4)
 Chart from table (WordChartObject) | form, chart, picker | Inspect in host | Source table → Table → Title → Line chart | error path | Guide, blank fields | [WordAutomation.swift](Sources/WordAutomation.swift#L82)
 Mail merge (WordMailMerge) | form, progress | import, export, live updates | One letter per row → Open CSV → Prepare combined DOCX → First letter preview | progress, error path | Guide | [WordTools.swift](Sources/WordTools.swift#L217)
 PDF page (WordPageObject) | form, progress | import | First → Last → Open PDF → PDF page preview | explicit accessibility, progress, error path | Guide, blank fields | [WordTools.swift](Sources/WordTools.swift#L312)
 Document templates (WordTemplateShelf) | form, progress | Section jumps and bookmark. swipe, review | Save the current document → Template name → Save on this iPhone → Templates | progress, error path | Guide, blank fields, section commands | [WordAutomation.swift](Sources/WordAutomation.swift#L157)
 More (WorkspaceGrid) | list, scroll, grid, picker, navigation | Section jumps and bookmark. search, delete, hold, editor sheet, drill down, live updates | Copy Friday link → Workspace category → Manage pinned workspaces → Compact rows | explicit accessibility, empty state, stored setting | Guide, section commands | [WorkspaceGrid.swift](Sources/WorkspaceGrid.swift#L180)
 World time (WorldClockTool) | gauge, scroll, picker | Inspect in host | Destination → Local time → Now | explicit accessibility, stored setting | Guide | [ToolLibrary.swift](Sources/ToolLibrary.swift#L316)

## Additional destinations inside a shared screen

View | Embedded title | Source
---|---|---
AssistantScreen | AI context | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L46)
AssistantScreen | Friday | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L46)
AssistantScreen | Friday settings | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L46)
ConversationArchive | Transcript | [ConversationArchive.swift](Sources/ConversationArchive.swift#L4)
ConversationArchive | Saved chats | [ConversationArchive.swift](Sources/ConversationArchive.swift#L4)
ConversationRecall | Recall a chat | [ConversationArchive.swift](Sources/ConversationArchive.swift#L62)
ConversationRecall | Review exact text | [ConversationArchive.swift](Sources/ConversationArchive.swift#L62)
CrewConsult | Evidence review | [MissionRooms.swift](Sources/MissionRooms.swift#L468)
CrewConsult | Review disclosure | [MissionRooms.swift](Sources/MissionRooms.swift#L468)
CrewProfile | Disclosure review | [MissionRooms.swift](Sources/MissionRooms.swift#L125)
CrewProfile | Agent profile | [MissionRooms.swift](Sources/MissionRooms.swift#L125)
GoogleCompose | Linked Gmail | [GoogleDesk.swift](Sources/GoogleDesk.swift#L296)
GoogleCompose | Confirm email | [GoogleDesk.swift](Sources/GoogleDesk.swift#L296)
LifeDirectory | All workspaces | [NativeDestinations.swift](Sources/NativeDestinations.swift#L89)
LifeDirectory | Life | [NativeDestinations.swift](Sources/NativeDestinations.swift#L89)
LiveAccess | Repair with Friday | [LiveAccess.swift](Sources/LiveAccess.swift#L3)
LiveAccess | Live checks | [LiveAccess.swift](Sources/LiveAccess.swift#L3)
OfficeDesk | Office | [OfficeDesk.swift](Sources/OfficeDesk.swift#L19)
OfficeDesk | Find and replace | [OfficeDesk.swift](Sources/OfficeDesk.swift#L19)

## Tools and calculators

Tool | Input or control | Operational test
---|---|---
Life systems and check-ins | heart | Open LifeModules from Tools and verify return and search state.
Insights and alerts | chart.bar | Open WeeklyInsights from Tools and verify return and search state.
Local specialists | person.3 | Open SpecialistDesk from Tools and verify return and search state.
Week and month planner | calendar | Open MonthPlan from Tools and verify return and search state.
Adaptive schedule | calendar | Open AdaptivePlanner from Tools and verify return and search state.
Decisions, evidence and training | list.clipboard | Open ReviewTools from Tools and verify return and search state.
Offline backup and recovery | lock.doc | Open LocalRecovery from Tools and verify return and search state.
Tasks and deadlines | checklist | Open TasksScreen from Tools and verify return and search state.
Progress, habits and routines | flag | Open ProgressDesk from Tools and verify return and search state.
Calendar | calendar | Open NativeCalendarScreen from Tools and verify return and search state.
Reminders | bell | Open NativeReminderScreen from Tools and verify return and search state.
Saved conversations | message | Open ConversationArchive from Tools and verify return and search state.
Memory | brain | Open NativeMemoryScreen from Tools and verify return and search state.
Profile | person | Open ProfileInterview from Tools and verify return and search state.
Wellness and daily entries | heart | Open DailyBook from Tools and verify return and search state.
Bills and subscriptions | calendar | Open BillDesk from Tools and verify return and search state.
Accounts | building.columns | Open NativeFinanceScreen from Tools and verify return and search state.
Monthly budget | chart.bar | Open MonthlyBudget from Tools and verify return and search state.
Debt, spending and income review | chart.line.uptrend.xyaxis | Open FinanceReview from Tools and verify return and search state.
Transaction import | arrow.down.doc | Open LedgerImport from Tools and verify return and search state.
Studio, OCR and drafts | doc.text | Open NativeStudio from Tools and verify return and search state.
Documents and spreadsheets | tablecells | Open OfficeDesk from Tools and verify return and search state.
Camera, photos and PDF annotations | photo | Open MediaDesk from Tools and verify return and search state.
Mail and SMS templates | envelope | Open MessageDesk from Tools and verify return and search state.
Inbox | tray | Open MailDesk from Tools and verify return and search state.
Writing statistics | textformat | Open TextMetrics from Tools and verify return and search state.
AI, search, news, papers and weather | magnifyingglass | Open ResearchDesk from Tools and verify return and search state.
Scheduled agents | clock | Open AgentDesk from Tools and verify return and search state.
Permissions and diagnostics | lock.shield | Open PermissionDesk from Tools and verify return and search state.
Private backend | server.rack | Open NativeBackendSettingsScreen from Tools and verify return and search state.
Encrypted sync | lock | Open NativeVaultSettingsScreen from Tools and verify return and search state.
Restore web backup | archivebox | Open ArchiveImport from Tools and verify return and search state.
Trip packing checklist | suitcase | Open PackingTool from Tools and verify return and search state.
Flight arrival across time zones | airplane | Open FlightClock from Tools and verify return and search state.
Directions in Maps | map | Open TravelTool from Tools and verify return and search state.
World time | globe | Open WorldClockTool from Tools and verify return and search state.
Debt payoff | Balance,Annual rate %,Monthly payment | Verify months, invalid input, clearing and sharing the result.
Monthly loan payment | Principal,Annual rate %,Months | Verify USD, invalid input, clearing and sharing the result.
Savings timeline | Target,Saved,Monthly contribution | Verify months, invalid input, clearing and sharing the result.
Cash flow forecast | Monthly income,Monthly spending,Months | Verify USD, invalid input, clearing and sharing the result.
Reserve coverage | Liquid savings,Monthly expenses | Verify months, invalid input, clearing and sharing the result.
Net worth | Assets,Liabilities | Verify USD, invalid input, clearing and sharing the result.
Savings rate | Income,Expenses | Verify %, invalid input, clearing and sharing the result.
Subscription annual cost | Price,Payments per year | Verify USD, invalid input, clearing and sharing the result.
Break-even sales | Fixed cost,Unit price,Unit cost | Verify units, invalid input, clearing and sharing the result.
Photography quote | Hours,Hourly fee,Expenses | Verify USD, invalid input, clearing and sharing the result.
Split a check | Total,Tip %,People | Verify USD per person, invalid input, clearing and sharing the result.
Sale price | Price,Discount %,Sales tax % | Verify USD, invalid input, clearing and sharing the result.
Fuel cost | Miles,Miles per gallon,Price per gallon | Verify USD, invalid input, clearing and sharing the result.
Travel duration | Miles,Average mph,Break minutes | Verify minutes, invalid input, clearing and sharing the result.
Training pace | Minutes,Distance in miles | Verify minutes per mile, invalid input, clearing and sharing the result.
Focus blocks | Available minutes,Work minutes,Break minutes | Verify blocks, invalid input, clearing and sharing the result.
Goal pace | Target,Completed,Days left | Verify per day, invalid input, clearing and sharing the result.
Photo print width | Pixels,Pixels per inch | Verify inches, invalid input, clearing and sharing the result.
Storage required | Files,Average MB | Verify GB, invalid input, clearing and sharing the result.
Download duration | Size in MB,Speed in Mbps | Verify seconds, invalid input, clearing and sharing the result.
Hyperfocal distance | Focal length mm,Aperture f-number,Circle of confusion mm | Verify meters, invalid input, clearing and sharing the result.
Horizontal angle of view | Sensor width mm,Focal length mm | Verify degrees, invalid input, clearing and sharing the result.
ND filter shutter time | Base exposure seconds,Filter stops | Verify seconds, invalid input, clearing and sharing the result.
Time-lapse capture duration | Final video seconds,Frames per second,Interval seconds | Verify seconds from first to last frame, invalid input, clearing and sharing the result.
Currency exchange after fees | Amount,Destination units per source unit,Fee % | Verify destination units, invalid input, clearing and sharing the result.
Fuel range with reserve | Fuel gallons,Miles per gallon,Reserve gallons | Verify miles, invalid input, clearing and sharing the result.
Trip lodging split | Nightly price including tax,Nights,Guests | Verify per guest, invalid input, clearing and sharing the result.
miles → kilometers | miles | One unit should produce 1.609344 kilometers.
kilometers → miles | kilometers | Round trip 1.609344 kilometers to one miles.
feet → meters | feet | One unit should produce 0.3048 meters.
meters → feet | meters | Round trip 0.3048 meters to one feet.
inches → centimeters | inches | One unit should produce 2.54 centimeters.
centimeters → inches | centimeters | Round trip 2.54 centimeters to one inches.
yards → meters | yards | One unit should produce 0.9144 meters.
meters → yards | meters | Round trip 0.9144 meters to one yards.
pounds → kilograms | pounds | One unit should produce 0.45359237 kilograms.
kilograms → pounds | kilograms | Round trip 0.45359237 kilograms to one pounds.
ounces → grams | ounces | One unit should produce 28.349523125 grams.
grams → ounces | grams | Round trip 28.349523125 grams to one ounces.
US gallons → liters | US gallons | One unit should produce 3.785411784 liters.
liters → US gallons | liters | Round trip 3.785411784 liters to one US gallons.
US fluid ounces → milliliters | US fluid ounces | One unit should produce 29.5735295625 milliliters.
milliliters → US fluid ounces | milliliters | Round trip 29.5735295625 milliliters to one US fluid ounces.
acres → square meters | acres | One unit should produce 4046.8564224 square meters.
square meters → acres | square meters | Round trip 4046.8564224 square meters to one acres.
mph → km/h | mph | One unit should produce 1.609344 km/h.
km/h → mph | km/h | Round trip 1.609344 km/h to one mph.
hours → minutes | hours | One unit should produce 60 minutes.
minutes → hours | minutes | Round trip 60 minutes to one hours.
days → hours | days | One unit should produce 24 hours.
hours → days | hours | Round trip 24 hours to one days.
kilocalories → kilojoules | kilocalories | One unit should produce 4.184 kilojoules.
kilojoules → kilocalories | kilojoules | Round trip 4.184 kilojoules to one kilocalories.
megabytes → bytes | megabytes | One unit should produce 1_000_000 bytes.
bytes → megabytes | bytes | Round trip 1_000_000 bytes to one megabytes.

## Life project record variants

Mode | Date and detail fields | Operational test
---|---|---
Person & birthday | Birthday, Connection,Interests,Favorite things,Contact preference | Create a person draft, cancel once, then save and compare its summary.
Check-in | Reach out, Last conversation,Question to ask,Preferred channel | Create a checkIn draft, cancel once, then save and compare its summary.
Conversation | Spoke on, What happened,Their perspective,What I need,Next request | Create a conversation draft, cancel once, then save and compare its summary.
Commitment | Due, Promised to,Deliverable,Next step | Create a promise draft, cancel once, then save and compare its summary.
Group activity | Meet at, Place,Guests,Plan,Backup plan | Create a activity draft, cancel once, then save and compare its summary.
Shared expense | Paid on, Paid by,Participants | Create a shared draft, cancel once, then save and compare its summary.
Job application | Follow up, Company,Contact,Required skills,My skills,Evidence of impact,Posting | Create a job draft, cancel once, then save and compare its summary.
Resume | Updated, Contact,Target role,Profile,Experience,Skills,Education,Projects | Create a resume draft, cancel once, then save and compare its summary.
Certification & study | Exam or milestone, Provider,Topics,Eligibility,Study plan,Next career step | Create a training draft, cancel once, then save and compare its summary.
Income target | Target date, Role,Next milestone | Create a income draft, cancel once, then save and compare its summary.
Article & evidence | Reviewed, Publisher,Claim,Supporting passage,Caveats | Create a article draft, cancel once, then save and compare its summary.
Product offer | Price checked, Seller,Specifications,Warranty,Trade-offs | Create a price draft, cancel once, then save and compare its summary.
Vacation plan | Departure, Destination,Travelers,Priorities,Emergency plan | Create a trip draft, cancel once, then save and compare its summary.
Itinerary stop | Arrive, Place,Address,Booking,What to do | Create a stop draft, cancel once, then save and compare its summary.
Transportation | Depart, From,To,Carrier or route | Create a ride draft, cancel once, then save and compare its summary.
Lodging | Check in, Address,Room details,Cancellation policy | Create a stay draft, cancel once, then save and compare its summary.
Trip expense | Paid on, Paid by,Category,Receipt | Create a expense draft, cancel once, then save and compare its summary.
Client & invoice | Follow up, Contact,Brief,Deliverables,Usage terms | Create a client draft, cancel once, then save and compare its summary.
Shoot concept | Shoot time, Subject,Location,Mood,Light,Equipment,Shot list | Create a shoot draft, cancel once, then save and compare its summary.
Equipment | Service date, Serial or label,Location,Condition | Create a gear draft, cancel once, then save and compare its summary.
Creative asset | Delivery, File reference,Tags,Rights,Backup location | Create a asset draft, cancel once, then save and compare its summary.
Photography business plan | Review, Audience,Offer,Marketing channel,Growth action | Create a business draft, cancel once, then save and compare its summary.
File & summary | Review, Tags,Author,Version,Source location | Create a document draft, cancel once, then save and compare its summary.
Rental option | Viewing, Address,Lease terms,Requirements | Create a rent draft, cancel once, then save and compare its summary.
Van or construction phase | Milestone, Design,Dependencies,Safety checks,Next step | Create a build draft, cancel once, then save and compare its summary.
Material | Needed by, Supplier,Unit,Specification | Create a material draft, cancel once, then save and compare its summary.
Mileage log | Drive date, Start,End,Purpose | Create a drive draft, cancel once, then save and compare its summary.
Vehicle document | Expires, Vehicle,Issuer,File reference,Renewal steps | Create a vehiclePaper draft, cancel once, then save and compare its summary.

## Embedded components, modifiers and simulator fixtures

Screen | Visual structure | Mechanics | Operational plan | Usability evidence | Friday | Source
---|---|---|---|---|---|---
 Activity Background (ActivityBackground) | Host layout | drill down | Automatic runs paused → Scheduled server operations → Mission limits and permissions → Friday and automation permissions | error path, stored setting | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L332)
 Activity Changes (ActivityChanges) | Host layout | drill down | Saved specialist reports → Reports and specialist tools → Friday changes → Decision history | Verify in host | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L395)
 Activity Checkpoints (ActivityCheckpoints) | Host layout | Inspect in host | Check ActivityCheckpoints in its host and return without losing state. | Verify in host | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L220)
 Activity Connections (ActivityConnections) | progress | drill down, review | Connection checks → Connections → Cancel automatic check → Test or retry connections | progress, stored setting | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L249)
 Activity Friday (ActivityFriday) | progress | Inspect in host | Friday → Approval requested → Respond to Friday | progress | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L71)
 Activity Gain (ActivityGain) | Host layout | Inspect in host | Check ActivityGain in its host and return without losing state. | explicit accessibility, stored setting | Host context | [FridayPreferences.swift](Sources/FridayPreferences.swift#L276)
 Activity Missions (ActivityMissions) | progress | swipe, drill down, review | Mission storage → Reload saved missions → Finished missions → Mission decisions | progress | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L97)
 Activity Watch (ActivityWatch) | Host layout | drill down | Apple Watch → Review Watch requests | Verify in host | Host context | [NativeActivityCenter.swift](Sources/NativeActivityCenter.swift#L227)
 Alert Row (AlertRow) | Host layout | Inspect in host | Check AlertRow in its host and return without losing state. | explicit accessibility | Host context | [NativeAlerts.swift](Sources/NativeAlerts.swift#L173)
 Apple Calendar Refresh (AppleCalendarRefresh) | Host layout | async, live updates | Check AppleCalendarRefresh in its host and return without losing state. | Verify in host | Host context | [AppleLinkMonitor.swift](Sources/AppleLinkMonitor.swift#L179)
 Apple Link Monitor (AppleLinkMonitor) | Host layout | async, live updates | Check AppleLinkMonitor in its host and return without losing state. | stored setting | Host context | [AppleLinkMonitor.swift](Sources/AppleLinkMonitor.swift#L149)
 Apple Reminders Section (AppleRemindersSection) | progress, picker | editor sheet, drill down, live updates | Apple Reminders → Task completion links → New Apple reminder → Due | progress, error path | Host context, blank fields | [AppleRemindersSection.swift](Sources/AppleRemindersSection.swift#L5)
 Attachment Panel (AttachmentPanel) | progress | import | Attach from Files → Remove | progress, error path | Host context | [Correspondence.swift](Sources/Correspondence.swift#L28)
 Audio Destination (AudioDestination) | native control | Inspect in host | Check AudioDestination in its host and return without losing state. | Verify in host | Host context | [VoiceControls.swift](Sources/VoiceControls.swift#L4)
 Board Editor (BoardEditor) | picker | Inspect in host | Home dashboard → Toggle card size → Hide → Add card | explicit accessibility | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L42)
 Calendar Editor (CalendarEditor) | system controller | Inspect in host | Check CalendarEditor in its host and return without losing state. | Verify in host | System UI | [CalendarEditor.swift](Sources/CalendarEditor.swift#L7)
 Cloud Code Sign In (CloudCodeSignIn) | Host layout | live updates | Request sign-in code → Email sign-in code → Verify and sign in | Verify in host | Host context | [CloudDesk.swift](Sources/CloudDesk.swift#L603)
 Compass Destinations (CompassDestinations) | navigation | editor sheet, alert, live updates | Today → Life → Friday → Missions | stored setting | Host context | [NativeDestinations.swift](Sources/NativeDestinations.swift#L274)
 Compass Pane (CompassPane) | Host layout | Inspect in host | Check CompassPane in its host and return without losing state. | explicit accessibility, stored setting | Host context | [CompassGlass.swift](Sources/CompassGlass.swift#L10)
 Compass Primary Action (CompassPrimaryAction) | form, list | Inspect in host | Check CompassPrimaryAction in its host and return without losing state. | explicit accessibility | Host context | [CompassGlass.swift](Sources/CompassGlass.swift#L59)
 Compass Sky (CompassSky) | Host layout | Inspect in host | Check CompassSky in its host and return without losing state. | Verify in host | Host context | [CompassGlass.swift](Sources/CompassGlass.swift#L5)
 Compass Sweep (CompassSweep) | timeline | Inspect in host | Check CompassSweep in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [FridayMotion.swift](Sources/FridayMotion.swift#L36)
 Connection Lifecycle (ConnectionLifecycle) | Host layout | live updates | Check ConnectionLifecycle in its host and return without losing state. | stored setting | Host context | [ConnectionEngine.swift](Sources/ConnectionEngine.swift#L241)
 Contact Address Picker (ContactAddressPicker) | picker, system controller | Inspect in host | Check ContactAddressPicker in its host and return without losing state. | Verify in host | System UI | [MessageDesk.swift](Sources/MessageDesk.swift#L285)
 Correspondence Shelf (CorrespondenceShelf) | picker | review | Folder → Save local copy → Search this folder → Move to folder | error path, stored setting | Host context | [Correspondence.swift](Sources/Correspondence.swift#L71)
 Crew Avatar (CrewAvatar) | Host layout | Inspect in host | Check CrewAvatar in its host and return without losing state. | explicit accessibility, motion setting | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L444)
 Crew Badge (CrewBadge) | Host layout | Inspect in host | Check CrewBadge in its host and return without losing state. | explicit accessibility | Host context | [MissionControl.swift](Sources/MissionControl.swift#L190)
 Crew Dictation (CrewDictation) | Host layout | async | Check CrewDictation in its host and return without losing state. | error path | Host context | [MissionRooms.swift](Sources/MissionRooms.swift#L6)
 Crew Orbit (CrewOrbit) | Host layout | drill down | Check CrewOrbit in its host and return without losing state. | explicit accessibility | Host context | [MissionControl.swift](Sources/MissionControl.swift#L206)
 Crew Row (CrewRow) | progress | Inspect in host | Check CrewRow in its host and return without losing state. | progress | Host context | [MissionControl.swift](Sources/MissionControl.swift#L230)
 Crew Stage (CrewStage) | Host layout | Inspect in host | Check CrewStage in its host and return without losing state. | explicit accessibility, motion setting | Host context | [MissionControl.swift](Sources/MissionControl.swift#L198)
 Daily Dashboard (DailyDashboard) | Host layout | drill down | Health today → Cash flow today | Verify in host | Host context | [DailyDashboard.swift](Sources/DailyDashboard.swift#L4)
 Daily Suggestion (DailySuggestion) | Host layout | drill down | Review today’s priorities → Dismiss today | stored setting | Host context | [ReviewJournal.swift](Sources/ReviewJournal.swift#L20)
 Day Compass (DayCompass) | Host layout | Inspect in host | Today’s planner | explicit accessibility, stored setting, motion setting | Host context | [Atlas.swift](Sources/Atlas.swift#L11)
 Destination Close Bar (DestinationCloseBar) | Host layout | Inspect in host | Done | Verify in host | Host context | [NativeDestinations.swift](Sources/NativeDestinations.swift#L216)
 Empty Panel (EmptyPanel) | Host layout | Inspect in host | Check EmptyPanel in its host and return without losing state. | Verify in host | Host context | [RootView.swift](Sources/RootView.swift#L1008)
 Energy Picker (EnergyPicker) | picker | Inspect in host | Check EnergyPicker in its host and return without losing state. | stored setting | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L16)
 Field Camera (FieldCamera) | system controller | Inspect in host | Check FieldCamera in its host and return without losing state. | Verify in host | System UI | [FieldTools.swift](Sources/FieldTools.swift#L5)
 Field Presence (FieldPresence) | Host layout | async, live updates | Check FieldPresence in its host and return without losing state. | explicit accessibility, stored setting | Host context | [WorkspaceJourney.swift](Sources/WorkspaceJourney.swift#L89)
 Finance Monitor (FinanceMonitor) | Host layout | async, live updates | Provider monitoring → Check cached data while viewing Finances → Check connection status | error path, stored setting | Host context | [FinanceMonitor.swift](Sources/FinanceMonitor.swift#L3)
 Friday Access (FridayAccess) | Host layout | live updates | Check FridayAccess in its host and return without losing state. | stored setting | Host context | [FridayAccess.swift](Sources/FridayAccess.swift#L64)
 Friday Audio Meter Strip (FridayAudioMeterStrip) | Host layout | Inspect in host | Check FridayAudioMeterStrip in its host and return without losing state. | explicit accessibility, stored setting | Host context | [FridayTouch.swift](Sources/FridayTouch.swift#L52)
 Friday Bubble (FridayBubble) | Host layout | hold, drag, async, live updates | Copy reply → Read full reply → Replay speech → Reply | explicit accessibility, stored setting | Host context | [FridayBubble.swift](Sources/FridayBubble.swift#L3)
 Friday Conversation Destination (FridayConversationDestination) | navigation | Inspect in host | Check FridayConversationDestination in its host and return without losing state. | Verify in host | Host context | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L41)
 Friday Conversation Setup (FridayConversationSetup) | Host layout | Inspect in host | Enable Friday-led voice conversations | stored setting | Host context | [FridayConversationSetup.swift](Sources/FridayConversationSetup.swift#L5)
 Friday Core (FridayCore) | canvas, timeline | Inspect in host | Check FridayCore in its host and return without losing state. | explicit accessibility | Host context | [FridayDisplay.swift](Sources/FridayDisplay.swift#L392)
 Friday Header Control (FridayHeaderControl) | native control | Inspect in host | Check FridayHeaderControl in its host and return without losing state. | explicit accessibility | Host context | [FridayPreferences.swift](Sources/FridayPreferences.swift#L4)
 Friday Home (FridayHome) | navigation | editor sheet | Friday Life Setup → Close → Open cinematic Friday | explicit accessibility, stored setting | Host context | [FridayPreferences.swift](Sources/FridayPreferences.swift#L38)
 Friday Living Layer (FridayLivingLayer) | Host layout | async, live updates | Check FridayLivingLayer in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [FridayLivingLayer.swift](Sources/FridayLivingLayer.swift#L6)
 Friday Option Editor (FridayOptionEditor) | Host layout | Inspect in host | Choice | Verify in host | Host context | [FridayReasoning.swift](Sources/FridayReasoning.swift#L16)
 Friday Personality Panel (FridayPersonalityPanel) | picker | drill down, async | Tone → Humor → Sarcasm → Enthusiasm | stored setting | Host context | [FridayPersonalityPanel.swift](Sources/FridayPersonalityPanel.swift#L3)
 Friday Portrait (FridayPortrait) | Host layout | Inspect in host | Check FridayPortrait in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [FridayPortrait.swift](Sources/FridayPortrait.swift#L9)
 Friday Session Events (FridaySessionEvents) | Host layout | live updates | Check FridaySessionEvents in its host and return without losing state. | Verify in host | Host context | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L18)
 Friday Surface (FridaySurface) | Host layout | Inspect in host | Stop | explicit accessibility, stored setting, motion setting | Host context | [FridayTouch.swift](Sources/FridayTouch.swift#L3)
 Friday Surface Bounds (FridaySurfaceBounds) | Host layout | Inspect in host | Check FridaySurfaceBounds in its host and return without losing state. | Verify in host | Host context | [FridayGravity.swift](Sources/FridayGravity.swift#L5)
 Friday Visibility Switch (FridayVisibilitySwitch) | native control | Inspect in host | Check FridayVisibilitySwitch in its host and return without losing state. | explicit accessibility | Host context | [FridayPreferences.swift](Sources/FridayPreferences.swift#L21)
 Friday Voice Engine Picker (FridayVoiceEnginePicker) | picker | review, live updates | Adaptive Kokoro speech → Allow this server → Cancel → British English voice | stored setting | Host context | [VoiceControls.swift](Sources/VoiceControls.swift#L13)
 Friday Wave (FridayWave) | canvas, timeline | Inspect in host | Check FridayWave in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [FridayMotion.swift](Sources/FridayMotion.swift#L6)
 Glass Preferences (GlassPreferences) | Host layout | Inspect in host | Appearance → Glass transparency | explicit accessibility, stored setting | Host context | [CompassGlass.swift](Sources/CompassGlass.swift#L168)
 Gravity Preview (GravityPreview) | Host layout | Inspect in host | Check GravityPreview in its host and return without losing state. | stored setting | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L6)
 Guide Presentation (GuidePresentation) | Host layout | Inspect in host | Check GuidePresentation in its host and return without losing state. | Verify in host | Host context | [VerificationCenter.swift](Sources/VerificationCenter.swift#L269)
 Guided Interview (GuidedInterview) | scroll, progress | drill down, review | Your answer → Ask Friday a follow-up → Optional clarification → Add clarification to my answer | progress, error path, stored setting | Host context | [ProfileInterview.swift](Sources/ProfileInterview.swift#L55)
 Guided Walkthrough (GuidedWalkthrough) | scroll, navigation | drill down, async, live updates | Previous step → Skip → Pause → Retry | explicit accessibility, empty state, error path, stored setting | Host context | [GuidedWalkthrough.swift](Sources/GuidedWalkthrough.swift#L64)
 Home Activity Link (HomeActivityLink) | Host layout | drill down | Activity | explicit accessibility | Host context | [RootView.swift](Sources/RootView.swift#L247)
 Level Dial (LevelDial) | Host layout | Inspect in host | Check LevelDial in its host and return without losing state. | explicit accessibility | Host context | [GrowthDesk.swift](Sources/GrowthDesk.swift#L97)
 Life Assist (LifeAssist) | progress, picker | drill down | Project assistant → Discover and monitor public sources → Analyze requirements and skill gaps → Classify claim and review evidence | progress, error path | Host context, blank fields | [LifeAssist.swift](Sources/LifeAssist.swift#L4)
 Life Comparison (LifeComparison) | Host layout | share | Group costs → Source comparison • your assessments → Trip budget → Business overview | Verify in host | Host context | [LifeProjectsDesk.swift](Sources/LifeProjectsDesk.swift#L150)
 Life Launch Row (LifeLaunchRow) | Host layout | swipe, hold, drill down | Check LifeLaunchRow in its host and return without losing state. | explicit accessibility, stored setting | Host context | [NativeDestinations.swift](Sources/NativeDestinations.swift#L52)
 Life Layout Review (LifeLayoutReview) | Host layout | Inspect in host | Keep current value and release undo → Restore  → Apply to  | error path | Host context | [LifeApplication.swift](Sources/LifeApplication.swift#L3)
 Life Notification Review (LifeNotificationReview) | Host layout | Inspect in host | Restore alert  → Keep alert  → Apply alert  | error path | Host context | [LifeApplication.swift](Sources/LifeApplication.swift#L217)
 Life Place Search (LifePlaceSearch) | progress, picker | Inspect in host | City, neighborhood or landmark → Find → Search Apple Maps → Use this place | progress, error path | Host context, blank fields | [LifePlaceSearch.swift](Sources/LifePlaceSearch.swift#L4)
 Life Pulse Link (LifePulseLink) | timeline | drill down | Next move → Review progress | Verify in host | Host context | [LifePulseDesk.swift](Sources/LifePulseDesk.swift#L44)
 Life Record Review (LifeRecordReview) | Host layout | review | Review new  → Undo or check interrupted save → Keep record and forget undo → Create  | error path | Host context | [LifeRecordReview.swift](Sources/LifeRecordReview.swift#L4)
 Life Row (LifeRow) | Host layout | Inspect in host | Check LifeRow in its host and return without losing state. | Verify in host | Host context | [LifeProjectsDesk.swift](Sources/LifeProjectsDesk.swift#L47)
 Life Schedule Review (LifeScheduleReview) | Host layout | review, live updates | Add to Adaptive Planner → Cancel → Undo import | error path | Host context | [LifeApplication.swift](Sources/LifeApplication.swift#L156)
 Life Watch Panel (LifeWatchPanel) | progress | async | Saved public searches → Remove saved search → Refresh searches now | progress, error path, stored setting | Host context | [LifeDiscovery.swift](Sources/LifeDiscovery.swift#L224)
 Living Orb (LivingOrb) | Host layout | Inspect in host | Friday | explicit accessibility, stored setting | Host context | [FridayLivingLayer.swift](Sources/FridayLivingLayer.swift#L188)
 Mail Sheet (MailSheet) | system controller | Inspect in host | Check MailSheet in its host and return without losing state. | error path | System UI | [Connected.swift](Sources/Connected.swift#L332)
 Memory Map (MemoryMap) | canvas, picker | Inspect in host | Explore a memory | explicit accessibility, stored setting, motion setting | Host context | [GoldAtlas.swift](Sources/GoldAtlas.swift#L80)
 Metric Card (MetricCard) | Host layout | Inspect in host | Check MetricCard in its host and return without losing state. | explicit accessibility | Host context | [RootView.swift](Sources/RootView.swift#L979)
 Mission Host (MissionHost) | navigation | editor sheet, live updates | Close | Verify in host | Host context | [MissionControl.swift](Sources/MissionControl.swift#L5)
 Mission Recovery List (MissionRecoveryList) | Host layout | drill down, review | Unfinished AI missions → Delete checkpoint | error path | Host context | [RemoteMission.swift](Sources/RemoteMission.swift#L387)
 Mission Schedules (MissionSchedules) | picker | Inspect in host | Scheduled specialists → Starting → Repeat → Schedule local report | error path | Host context | [SpecialistDesk.swift](Sources/SpecialistDesk.swift#L324)
 Missions Destination (MissionsDestination) | navigation | drill down | Activity → Permissions and limits | explicit accessibility | Guide | [NativeDestinations.swift](Sources/NativeDestinations.swift#L194)
 Monitor Follow Up (MonitorFollowUp) | picker | Inspect in host | Due → Save review task → Save result to Studio | error path | Host context | [MonitorRules.swift](Sources/MonitorRules.swift#L94)
 Native Compass Tab View (NativeCompassTabView) | navigation | editor sheet, async, live updates | Done | error path, stored setting | Host context | [RootView.swift](Sources/RootView.swift#L168)
 Native Settings Links (NativeSettingsLinks) | Host layout | drill down | Backend connection | Verify in host | Host context | [NativeFeatureViews.swift](Sources/NativeFeatureViews.swift#L1955)
 Orbit Composer (OrbitComposer) | scroll | async | Cancel → Confirm → Ask Friday → Send | explicit accessibility | Host context | [FridayOrbit.swift](Sources/FridayOrbit.swift#L15)
 Orbit Host (OrbitHost) | Host layout | Inspect in host | Check OrbitHost in its host and return without losing state. | Verify in host | Host context | [FridayOrbit.swift](Sources/FridayOrbit.swift#L88)
 Orbit Sheet (OrbitSheet) | Host layout | Inspect in host | Check OrbitSheet in its host and return without losing state. | Verify in host | Host context | [FridayOrbit.swift](Sources/FridayOrbit.swift#L118)
 PDFSurface (PDFSurface) | native control | Inspect in host | Check PDFSurface in its host and return without losing state. | Verify in host | Host context | [PDFMarkupDesk.swift](Sources/PDFMarkupDesk.swift#L6)
 Page Identity (PageIdentity) | Host layout | Inspect in host | Check PageIdentity in its host and return without losing state. | Verify in host | Host context | [WorkspaceKnowledge.swift](Sources/WorkspaceKnowledge.swift#L49)
 Paragraph List (ParagraphList) | list | delete, drill down | Add paragraph | explicit accessibility | Host context | [ParagraphList.swift](Sources/ParagraphList.swift#L4)
 Password Recovery (PasswordRecovery) | Host layout | live updates | Email recovery code → Recovery code → New password (8+ characters) → Confirm new password | Verify in host | Host context | [CloudDesk.swift](Sources/CloudDesk.swift#L560)
 Presence Calibration (PresenceCalibration) | Host layout | async | Presence | explicit accessibility | Host context | [FridaySimulatorCheck.swift](Sources/FridaySimulatorCheck.swift#L408)
 Presence Controls (PresenceControls) | picker | Inspect in host | Adapt to space and activity → Presence → Open fullscreen presence → Energy detail | explicit accessibility, stored setting | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L33)
 Presence Scene (PresenceScene) | Host layout | Inspect in host | Check PresenceScene in its host and return without losing state. | Verify in host | Host context | [FridayDisplay.swift](Sources/FridayDisplay.swift#L274)
 Projection Briefing (ProjectionBriefing) | chart, scroll, progress, picker | drill down, async | Refresh → Retry → Complete days → Inspect entries | explicit accessibility, progress, error path | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L291)
 Projection Missions (ProjectionMissions) | Host layout | drill down | Open Mission Control | Verify in host | Host context | [GravityPreview.swift](Sources/GravityPreview.swift#L387)
 Projection Surface (ProjectionSurface) | native control | Inspect in host | Check ProjectionSurface in its host and return without losing state. | explicit accessibility | Host context | [FridayDisplay.swift](Sources/FridayDisplay.swift#L541)
 Recovery Rehearsal (RecoveryRehearsal) | progress | live updates | Test a complete restore in memory | progress, error path | Host context | [LocalRecovery.swift](Sources/LocalRecovery.swift#L315)
 Recovery Rotation Panel (RecoveryRotationPanel) | Host layout | review, live updates | Protected checkpoints → Save encrypted checkpoints → Also check during iOS background refresh → Save checkpoint now | error path, stored setting | Host context | [RecoveryRotation.swift](Sources/RecoveryRotation.swift#L49)
 Relaunch Probe (RelaunchProbe) | Host layout | async | Check RelaunchProbe in its host and return without losing state. | error path | Host context | [FridaySimulatorCheck.swift](Sources/FridaySimulatorCheck.swift#L439)
 Remember Device Panel (RememberDevicePanel) | picker | Inspect in host | Forget this device → Remember for | error path, stored setting | Host context | [FridayAccess.swift](Sources/FridayAccess.swift#L17)
 Remember Entry (RememberEntry) | Host layout | async, live updates | Check RememberEntry in its host and return without losing state. | Verify in host | Host context | [SavedEntry.swift](Sources/SavedEntry.swift#L11)
 Research Filing (ResearchFiling) | Host layout | live updates | Existing folders → Folder name → Save local copy | error path | Host context, blank fields | [DocumentIndex.swift](Sources/DocumentIndex.swift#L6)
 Rig Calibration Scene (RigCalibrationScene) | Host layout | async, live updates | Check RigCalibrationScene in its host and return without losing state. | Verify in host | Host context | [FridayDisplay.swift](Sources/FridayDisplay.swift#L504)
 Route Selection (RouteSelection) | Host layout | Inspect in host | Remove → Add workspace | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L17)
 Routine Requirements (RoutineRequirements) | picker | Inspect in host | Completed task → Today’s log entry | Verify in host | Host context | [RoutineDesk.swift](Sources/RoutineDesk.swift#L253)
 Run Controls (RunControls) | picker | Inspect in host | Text → Optional HTTPS hyperlink → Highlight → Baseline | Verify in host | Host context | [ParagraphList.swift](Sources/ParagraphList.swift#L64)
 Section Heading (SectionHeading) | Host layout | Inspect in host | Check SectionHeading in its host and return without losing state. | explicit accessibility | Host context | [RootView.swift](Sources/RootView.swift#L997)
 Simulator Guide Host (SimulatorGuideHost) | Host layout | Inspect in host | Check SimulatorGuideHost in its host and return without losing state. | Verify in host | Host context | [FridaySimulatorCheck.swift](Sources/FridaySimulatorCheck.swift#L518)
 Slider Row (SliderRow) | Host layout | Inspect in host | Check SliderRow in its host and return without losing state. | explicit accessibility | Host context | [AppearanceStudio.swift](Sources/AppearanceStudio.swift#L286)
 Source Citation (SourceCitation) | Host layout | drill down | Review evidence | Verify in host | Host context | [ResearchMonitor.swift](Sources/ResearchMonitor.swift#L3)
 Studio Assistant (StudioAssistant) | scroll, navigation | editor sheet | Start or stop listening → Expand Friday → Done | explicit accessibility, motion setting | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L169)
 Studio Backdrop (StudioBackdrop) | canvas, timeline | async | Check StudioBackdrop in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [StudioRuntime.swift](Sources/StudioRuntime.swift#L267)
 Studio Briefing (StudioBriefing) | Host layout | async, live updates | Friday briefing → Hide results | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L242)
 Studio Dock (StudioDock) | scroll | drill down | Check StudioDock in its host and return without losing state. | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L114)
 Studio Move (StudioMove) | Host layout | Inspect in host | Move up → Move down | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L5)
 Studio Root Signals (StudioRootSignals) | Host layout | async, live updates | Check StudioRootSignals in its host and return without losing state. | stored setting | Host context | [StudioRuntime.swift](Sources/StudioRuntime.swift#L152)
 Studio Route (StudioRoute) | Host layout | Inspect in host | Check StudioRoute in its host and return without losing state. | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L130)
 Studio Sample (StudioSample) | Host layout | Inspect in host | Live preview → Opaque surfaces | explicit accessibility | Host context | [AppearanceStudio.swift](Sources/AppearanceStudio.swift#L257)
 Studio Scope (StudioScope) | Host layout | Inspect in host | Check StudioScope in its host and return without losing state. | stored setting | Host context | [StudioRuntime.swift](Sources/StudioRuntime.swift#L236)
 Studio Treatment (StudioTreatment) | Host layout | Inspect in host | Check StudioTreatment in its host and return without losing state. | explicit accessibility, motion setting | Host context | [StudioRuntime.swift](Sources/StudioRuntime.swift#L202)
 System Message Composer (SystemMessageComposer) | system controller | Inspect in host | Check SystemMessageComposer in its host and return without losing state. | error path | System UI | [MessageDesk.swift](Sources/MessageDesk.swift#L219)
 Task Row (TaskRow) | Host layout | swipe, editor sheet, alert | Edit → OK | explicit accessibility, error path | Host context | [RootView.swift](Sources/RootView.swift#L649)
 Task Week Chart (TaskWeekChart) | chart | Inspect in host | Check TaskWeekChart in its host and return without losing state. | Verify in host | Host context | [BoardEditor.swift](Sources/BoardEditor.swift#L141)
 Theme Controls (ThemeControls) | picker | Inspect in host | Mode → Accent → Secondary → Background | Verify in host | Host context | [AppearanceStudio.swift](Sources/AppearanceStudio.swift#L302)
 Tinted Rig (TintedRig) | Host layout | Inspect in host | Check TintedRig in its host and return without losing state. | stored setting | Host context | [FridayPortrait.swift](Sources/FridayPortrait.swift#L128)
 Today Actions (TodayActions) | Host layout | Inspect in host | Profile → Settings → Ask Friday → Friday commands | explicit accessibility, stored setting | Host context | [NativeDestinations.swift](Sources/NativeDestinations.swift#L347)
 Tool Orbit (ToolOrbit) | picker | Inspect in host | Tool category | explicit accessibility, stored setting, motion setting | Host context | [GoldAtlas.swift](Sources/GoldAtlas.swift#L6)
 Transparency Slider (TransparencySlider) | native control | Inspect in host | Check TransparencySlider in its host and return without losing state. | explicit accessibility | Host context | [CompassGlass.swift](Sources/CompassGlass.swift#L144)
 Trend Plot (TrendPlot) | chart | Inspect in host | Check TrendPlot in its host and return without losing state. | explicit accessibility | Host context | [TrendsDashboard.swift](Sources/TrendsDashboard.swift#L169)
 Universal Link Receiver (UniversalLinkReceiver) | Host layout | Inspect in host | Check UniversalLinkReceiver in its host and return without losing state. | Verify in host | Host context | [UniversalLink.swift](Sources/UniversalLink.swift#L43)
 Vault Decisions (VaultDecisions) | Host layout | review | Discard choices → Apply and sync | Verify in host | Host context | [VaultReviewViews.swift](Sources/VaultReviewViews.swift#L60)
 Vault Foreground Retry (VaultForegroundRetry) | Host layout | async, live updates | Check VaultForegroundRetry in its host and return without losing state. | stored setting | Host context | [VaultReviewViews.swift](Sources/VaultReviewViews.swift#L5)
 Vault Sync Options (VaultSyncOptions) | picker | review, live updates | Sync preferences → While unlocked → Also sync after local saves → Allow encrypted background sync | error path, stored setting | Host context | [VaultReviewViews.swift](Sources/VaultReviewViews.swift#L212)
 Verification Home Link (VerificationHomeLink) | Host layout | drill down | Startup & Verification | explicit accessibility | Host context | [VerificationCenter.swift](Sources/VerificationCenter.swift#L621)
 Verification Host (VerificationHost) | navigation | editor sheet, async, live updates | Done | Verify in host | Host context | [VerificationCenter.swift](Sources/VerificationCenter.swift#L282)
 Vital Money Field (VitalMoneyField) | Host layout | Inspect in host | Check VitalMoneyField in its host and return without losing state. | explicit accessibility | Host context | [VitalityDesk.swift](Sources/VitalityDesk.swift#L70)
 Voice Controls (VoiceControls) | picker | live updates | Sentence pitch, speed and pauses → Dictation language → Microphone → Require wired headphones or Bluetooth | explicit accessibility, stored setting | Host context | [VoiceControls.swift](Sources/VoiceControls.swift#L67)
 Watch Workout Panel (WatchWorkoutPanel) | Host layout | Inspect in host | Watch workout sync → Stop workout import → Refresh workouts → Pause import | stored setting | Host context | [WatchWorkoutSync.swift](Sources/WatchWorkoutSync.swift#L169)
 Week Rail (WeekRail) | scroll | Inspect in host | Check WeekRail in its host and return without losing state. | explicit accessibility | Host context | [Atlas.swift](Sources/Atlas.swift#L77)
 Word Cell Merge (WordCellMerge) | Host layout | Inspect in host | Merge right → Merge down | explicit accessibility | Host context | [WordTools.swift](Sources/WordTools.swift#L165)
 Word Paragraph Settings (WordParagraphSettings) | picker | Inspect in host | Picture → Alternative text → Callout background → Keep paragraph on one page | explicit accessibility | Host context | [WordTools.swift](Sources/WordTools.swift#L179)
 Word Table Editor (WordTableEditor) | Host layout | Inspect in host | Table layout → Repeat header row → Shade alternate rows → Keep each row together | Verify in host | Host context | [WordTools.swift](Sources/WordTools.swift#L103)
 Word Tools (WordTools) | picker | drill down, review, async | Paper → Landscape → Header on each page → Footer on each page | Verify in host | Host context, blank fields | [WordTools.swift](Sources/WordTools.swift#L8)
 Workspace Card (WorkspaceCard) | Host layout | Inspect in host | Check WorkspaceCard in its host and return without losing state. | Verify in host | Host context | [Atlas.swift](Sources/Atlas.swift#L56)
 Workspace Journey (WorkspaceJourney) | scroll | hold, async | Check WorkspaceJourney in its host and return without losing state. | explicit accessibility, stored setting, motion setting | Host context | [WorkspaceJourney.swift](Sources/WorkspaceJourney.swift#L3)
 Wrist Review (WristReview) | Host layout | Inspect in host | Allow Friday questions while iPhone is unlocked → Include today’s income and expenses → Include next three appointment titles and times → Send one-day briefing | error path, stored setting | Host context | [WristInbox.swift](Sources/WristInbox.swift#L92)

## Additional Apple targets

Type | Target | Check
---|---|---
WatchCompanion | WatchSources | Separate Apple provisioning and hardware required. Excluded from Personal.
CompassWidgetView | WidgetSources | Separate Apple provisioning and hardware required. Excluded from Personal.
CompassWidget | WidgetSources | Separate Apple provisioning and hardware required. Excluded from Personal.
CompassFocusWidget | WidgetSources | Separate Apple provisioning and hardware required. Excluded from Personal.
WristFace | WristWidget | Separate Apple provisioning and hardware required. Excluded from Personal.
CompassWristWidget | WristWidget | Separate Apple provisioning and hardware required. Excluded from Personal.
