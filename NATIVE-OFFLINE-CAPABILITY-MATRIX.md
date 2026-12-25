# Compass native offline capability matrix

This matrix describes the current native-v2 branch. A native screen or local record form is not full feature parity.

| Workspace | Works without web in current native v2 | Still requires migration or a connection |
|---|---|---|
| Planning | Native task and goal planner, due dates, priorities, completion tracking, daily/weekly/monthly recurring task generation and completion totals | Calendar views, reminder linkage, richer progress analytics and full existing-data parity |
| Money | Local income/expense ledger, category budget targets and totals, expense-by-category chart, six-month income/expense chart | Automatic budget periods, account imports, reconciliation and connected financial providers |
| Health | Read-only seven-day HealthKit steps, active energy and exercise metrics after permission | Trends, device validation, historical import and full wellness workflows |
| Studio | Local PDF text extraction, on-device OCR for scanned PDFs (up to 20 pages), TXT export, text and Markdown editing with preview and quick-format controls, UTF-8 text import, saved local projects and TXT export | DOCX/XLSX workflows, image tools, rich layout editing and sharing |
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
| AI | No provider call is made offline. Native provider settings use Keychain for the API key and explicit per-prompt approval. | Model inference requires internet and a configured compatible provider. Provider retention policies apply. |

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
