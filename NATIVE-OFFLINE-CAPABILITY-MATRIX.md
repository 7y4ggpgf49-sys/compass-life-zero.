# Compass native offline capability matrix

This matrix describes the current native-v2 branch. A native screen or local record form is not full feature parity.

| Workspace | Works without web in current native v2 | Still requires migration or a connection |
|---|---|---|
| Planning | Local records and completion toggles | Full task model, recurrence, calendar views, reminders, goals, progress and existing-data import |
| Money | Local entries with optional amount | Budgets, account imports, charts, reconciliation and all connected financial providers |
| Health | Local wellness notes | HealthKit permission/read flows, activity metrics, trends, device validation and existing-data import |
| Studio | Local project/document notes | File handling, PDF/DOCX/XLSX workflows, image tools, export and sharing |
| System | Workspace shell | Full settings, diagnostics, release checks and native permission controls |
| Chat | Local conversation notes | Full conversation engine, history migration, approved actions, voice and attachments |
| Agents | Local mission notes | Specialist execution, dependency graph, retries, worker handoffs and job history |
| Tools | Workspace shell and local notes | Individual calculators, converters, scanners and workflow actions |
| Memory | Local notes | Existing encrypted vault compatibility, search/retrieval, correction history and secure migration |
| Research | Local research notes | Source capture, live web retrieval, evidence checking and report generation |
| Voice | Workspace shell | Native speech recognition/synthesis, audio routing and supported foreground session behavior |
| Automation | Local reminder/workflow notes | Local notifications, recurrence, Shortcuts, scheduled execution and iOS background limits |
| Communications | Local draft notes | EventKit, mail/calendar connections, OAuth and approved external actions |
| Cloud & Sync | Local records remain on device | Encrypted backup, restore, revision checks and cross-device sync. These require a network. |
| Security | Local workspace shell | Face ID/Keychain vault integration, credential isolation, recovery and independent security review |
| AI | No provider call is made offline | Model inference requires a configured local model or an internet connection to an approved provider. |

## Current implementation

- SwiftUI application target, native navigation and searchable workspace list.
- SwiftData local record store, independent of WKWebView and remote hosting.
- Add and delete local records in supported workspaces.
- Completion toggles for Planning and Automation records.
- Money records accept an optional numeric amount.
- Clear offline state for AI, Voice and Cloud & Sync. The app does not silently attempt network calls.
- Existing web app and existing iPhone companion remain unchanged while parity work continues.

## Release gate

A workspace is complete only after its existing web behavior has been inventoried, native equivalents are implemented, old data has a tested import/export path, offline and error cases pass, and the app is tested on a physical iPhone. The current native-v2 branch is an offline foundation, not a finished replacement.
