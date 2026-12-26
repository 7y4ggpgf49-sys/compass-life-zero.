# Native coverage for the next consolidated test

This inventory maps the web directory in compact.js, the entries registered by other scripts and the log modules in core.js. It tracks source coverage. No WebView, embedded web bundle or Safari shell is used in the new screens. The latest additions have not gone through the consolidated test. Treat each row as pending validation. A matching destination does not certify every web control.

| Web destination or shortcut | Native location and scope | Remaining work |
|---|---|---|
| Home and command center | Home, personal greeting, goals, tasks, Watch counts | Home widget layout editor and full visual parity |
| Chat, voice, AI and backup provider | Assistant, saved conversations menu, Settings provider controls | Streaming, automatic opt-in history, alternative voice engines, Siri |
| Agents, mission control, reasoning, briefings, preferences | More → Local specialists combines selected reports from seven roles. Agents schedules public lookups. Research supports provider analysis | Persist specialist preferences and reusable multi-agent missions, remote handoffs and retries |
| Calendar, planner and adaptive schedule | Planner → Plan around calendar events, confirmed blocks, reservations, travel buffers and per-task durations | Cross-provider calendar reconciliation |
| Tasks, goals, workflows, dependent and recurring tasks, overdue recovery | Progress and habits, prerequisite, repeated successors, priority, goals, rescheduling | Multiple prerequisites, workflow templates, paused automations, location triggers |
| Daily alerts, reminders and follow-ups | Insights and alerts, Apple Reminders, timed notifications, bill tasks | Automated mail extraction and follow-up links |
| Money, CFO scenarios, income baseline, savings, recurring costs, debt comparison and bill reminders | Finances and Tools, budget, CSV, manual entries, debt strategies, bills, calculations and linked backend | Provider-specific imports, financial sync authorization, category budgets and historical net-worth chart |
| Health, fitness, strength, adaptive training | Life systems, Tools → Decisions, evidence and training, Apple Health in full build | Apple Health XML import, full sport programs and extended trends |
| Log and life management | Life systems covers all 26 core.js log types. Work and sleep use minutes. Vehicle and travel posts count as spending. Inventory stays separate | Fractional log precision, attachments, per-module advanced actions |
| Memory consolidation, conflict and extended review | Memory, search, duplicate prevention, swipe edit, recall | Conflict grouping, reversible merge, semantic search and expiration |
| Insights, seven-day analytics, weekly review and decision support | Insights and alerts, Progress, Decisions, evidence and training, Finance review | Full cross-domain dashboard |
| Profile, faith, growth, communication preferences and progression | Home interview, Faith and Learning logs, habits, goal progress | XP, skill trees, guided lessons and AI-driven personalization |
| Import, export, cloud sync and recovery drills | Import backup, Encrypted sync, offline recovery file with verification. Cloud records cover tasks, goals and memory only | No web credentials or attachment transfer. No automatic deletion propagation. Offline file excludes habit plans, bill schedules and preferences |
| Studio, Word, Excel, PDF reading, encrypted text library, CSV analysis and document finder | Studio drafts, OCR, Office editor, PDF annotation, photos, searchable log, encrypted offline export | Plain DOCX paragraphs, one 50×8 XLSX worksheet, basic formulas, limited CSV. Save copies before leaving. No macros, rich-layout preservation, per-file encryption or global attachment index |
| Reports, evidence review, research, papers, public news, weather and live information | Research to Studio, linked-source assessments, saved local reports, server scheduling | User assessments do not certify truth. Full document research folders and browser workflows pending |
| Email, iPhone actions and navigation | Mail, user-confirmed Messages and Mail templates, Maps routes and world time | Full Google account activation, contacts, phone actions and saved Shortcuts |
| Settings, permissions, diagnostics, integration readiness and security | Permissions and diagnostics, backend status, device authentication, key storage, local recovery | Full release verification, background delivery, app-specific onboarding and provider authorization tests |

## Remaining release gate

Use the consolidated device pass in README.md and add an upgrade from a populated 1.0 container. Re-import a web backup twice, compare amounts and timestamps, check daily alerts and verify that deleting a local copy does not erase the original web vault. Reopen exported documents in independent apps. Validate a complete build on the PR head before installing. Earlier builds do not include all of these changes.
