# Compass native offline capability matrix

This matrix describes the current native-v2 branch. A native screen or local record form is not full feature parity.

| Workspace | Works without web in current native v2 | Still requires migration or a connection |
|---|---|---|
| Planning | Native tasks, goals, due dates, priorities, dependencies, milestone verification linked to tasks, overdue/upcoming status, recurring task recovery, and EventKit event create/edit/delete conflict checks | Cross-device calendar sync, reminder linkage, legacy parity and physical-device verification |
| Money | Local ledger, category budgets, recurring bills, monthly budget pace forecasts, expense/category and six-month cash-flow charts, CSV import with duplicate reconciliation and invalid-row handling | Connected bank accounts, provider authentication, automatic transaction sync and changed/removed transaction reconciliation |
| Health | Read-only HealthKit activity history, custom named goals, configurable targets, goal success analytics, meal/workout logs and daily logged totals | Physical-device HealthKit permission/query testing and independent nutrition/workout verification |
| Studio | Text/Markdown/RTF editing, basic DOCX/XLSX import/export, local image filters/brightness/saturation/rotation and PNG export, PDF text extraction/OCR and page-note annotation/export | Full Office formatting fidelity, advanced crop/layout tools, PDF text editing and broader round-trip/device testing |
| System | Workspace shell | Full settings, diagnostics, release checks and native permission controls |
| Chat | Native conversation UI, searchable local message history including supported legacy imports, optional OpenAI-compatible replies with per-message approval and no automatic history/context attachment | Full legacy history migration, tool/action routing, attachments and robust streaming/cancellation |
| Agents | Local step-based mission checklists, explicit start, persisted progress, completion and reset | Specialist agent execution, dependency graph, retries, worker handoffs and job history |
| Tools | Offline arithmetic and distance calculators | Additional calculators, scanners and approved workflow actions |
| Memory | Separate device-only AES-GCM encrypted notes vault gated by Face ID or device passcode, relevance-ranked local text search while unlocked | Existing web-vault compatibility, semantic memory retrieval, correction history and secure migration |
| Research | Local source library plus explicit public HTTPS page capture with bounded text snapshots, title and description extraction | Automated evidence checking, JavaScript-rendered page support, scholarly search and report generation |
| Voice | Foreground speech recognition, transcript display, speech synthesis, explicit start/stop and permission gating | Audio interruption recovery, robust route changes and background/always-on behavior within iOS limits |
| Automation | One-time, daily, weekly and monthly local notification reminders, pending-list and cancel controls, plus workflow notes | Shortcuts, broader scheduled workflows and iOS background limits |
| Communications | Read next-30-day Apple Calendar events and create events in the default calendar after an explicit Save tap | Event editing/deletion, mail, OAuth and connected-service actions |
| Cloud & Sync | Local records remain on device | Encrypted backup, restore, revision checks and cross-device sync. These require a network. |
| Security | Local workspace shell | Face ID/Keychain vault integration, credential isolation, recovery and independent security review |
| AI | Primary and separately keyed fallback HTTPS providers, explicit prompt approval, streaming, token usage display, model-list lookup and error recovery. No provider call is made offline. | Model inference requires internet and configured keys. Provider capability metadata and failover behavior need live provider/device testing. Provider retention policies apply. |

## Current implementation

- SwiftUI application target, native navigation and searchable workspace list.
- SwiftData local record store, independent of WKWebView and remote hosting.
- Add and delete local records in supported workspaces.
- Completion toggles for Planning and Automation records.
- Money records accept an optional numeric amount.
- Clear offline state for AI, Voice and Cloud & Sync. The app does not silently attempt network calls.
- Native HealthKit, EventKit (read and create), PDFKit with on-device Vision OCR, CryptoKit, Keychain and LocalAuthentication feature screens.
- Native task/goal planning with recurring task generation, money ledger/budgets/bills, spending-by-category and six-month cash-flow charts, native Chat with searchable local history and explicit online prompt approval, public-page Research capture with local snapshots, native Studio text/Markdown editor with preview, quick formatting, local project storage and import/export, step-based agent mission checklists, offline calculators, preferences and device-authentication checks.
- Local importer for the old encrypted browser-vault backup format. Supported legacy collections: tasks, goals, bills, logs, chat and settings. Unsupported web-only module data and credentials remain outside the migration.
- Optional OpenAI-compatible HTTPS provider for AI, with Keychain-held credentials and a separate confirmation for each prompt. No conversation history or memory is sent automatically.
- No WKWebView is included in the native-v2 target.
- Existing web app and existing iPhone companion remain unchanged while parity work continues.

## Release gate

A workspace is complete only after its existing web behavior has been inventoried, native equivalents are implemented, old data has a tested import/export path, offline and error cases pass, and the app is tested on a physical iPhone. The current native-v2 branch is an offline foundation, not a finished replacement.
