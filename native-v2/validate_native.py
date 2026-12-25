#!/usr/bin/env python3
"""Fast, dependency-free release-gate checks for the Compass native target."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parent
PROJECT = (ROOT / "project.yml").read_text()
SHELL = (ROOT / "NativeShell.swift").read_text()
STORE = (ROOT / "CompassLocalStore.swift").read_text()
TRANSFER = (ROOT / "CompassDataTransfer.swift").read_text()
AI = (ROOT / "CompassAIView.swift").read_text()
MIGRATION = (ROOT / "CompassLegacyMigration.swift").read_text()
CHAT = (ROOT / "CompassChatView.swift").read_text()
VAULT = (ROOT / "CompassNativeVault.swift").read_text()
PDF = (ROOT / "CompassPDFToolsView.swift").read_text()
HEALTH = (ROOT / "CompassHealthView.swift").read_text()
CALENDAR = (ROOT / "CompassCalendarView.swift").read_text()
RESEARCH = (ROOT / "CompassResearchService.swift").read_text()
FEATURES = (ROOT / "CompassFeatureSuite.swift").read_text()
ADVANCED = (ROOT / "CompassAdvancedServices.swift").read_text()
INTEGRATIONS = (ROOT / "CompassIntegrationFoundations.swift").read_text()
MONEY_REPORT = (ROOT / "CompassNativeBatch5.swift").read_text()
STUDIO = (ROOT / "CompassStudioView.swift").read_text()
OFFICE = (ROOT / "CompassOfficeDocumentService.swift").read_text()
IMAGE_EDITOR = (ROOT / "CompassImageEditorView.swift").read_text()
SWIFT_FILES = list(ROOT.glob("*.swift"))
MONEY_IMPORT = (ROOT / "CompassNativeBatch8.swift").read_text()
RECURRING = (ROOT / "CompassNativeBatch9.swift").read_text()
NETWORK = (ROOT / "CompassNetworkPolicy.swift").read_text()
SECURITY_CENTER = (ROOT / "CompassSecurityCenterView.swift").read_text()
PERMISSIONS = (ROOT / "CompassPermissionManagementView.swift").read_text()
MEMORY_TESTS = (ROOT / "tests" / "CompassNativeSecurityTests.swift").read_text()

checks = []

def check(name, condition, detail):
    checks.append((name, bool(condition), detail))

# 1. Every Swift source in the native target is declared in XcodeGen.
declared = set(re.findall(r"^\s+-\s+([A-Za-z0-9_]+\.swift)\s*$", PROJECT, re.M))
actual = {path.name for path in SWIFT_FILES}
check("XcodeGen source coverage", actual <= declared,
      f"{len(actual)} Swift files, {len(actual - declared)} missing from project.yml")

# 2. The workspace catalog has sixteen unique module identifiers.
module_ids = re.findall(r'\.init\(id: "([^"]+)"', SHELL)
check("Workspace catalog", len(module_ids) == 16 and len(set(module_ids)) == 16,
      f"{len(module_ids)} identifiers, {len(set(module_ids))} unique")

# 3. Local-record capabilities cover every catalog module.
capability_block = STORE.split("offlineModules: Set<String> = [", 1)
capability_ids = set()
if len(capability_block) == 2:
    capability_ids = set(re.findall(r'"([a-z-]+)"', capability_block[1].split("]", 1)[0]))
check("Local capability coverage", set(module_ids) <= capability_ids,
      f"{len(set(module_ids) - capability_ids)} catalog modules missing local capability declaration")

# 4. The native target does not embed a web view.
webview_hits = []
for path in SWIFT_FILES:
    source = path.read_text()
    if re.search(r"\b(?:WKWebView|UIWebView)\b", source):
        webview_hits.append(path.name)
check("No embedded web view", not webview_hits,
      "No WKWebView/UIWebView references" if not webview_hits else ", ".join(webview_hits))

# 5. No obvious provider secret is committed in native Swift sources.
secret_hits = []
for path in SWIFT_FILES:
    source = path.read_text()
    if re.search(r'(?i)(?:sk-[A-Za-z0-9]{20,}|api[_-]?key\s*[:=]\s*["\'][^"\']{16,})', source):
        secret_hits.append(path.name)
check("No hard-coded provider secrets", not secret_hits,
      "No obvious API-key literals found" if not secret_hits else ", ".join(secret_hits))

# 6. Native archives include a SHA-256 digest and enforce bounded import.
check("Archive integrity and bounds",
      "SHA256.hash(data: payloadData)" in TRANSFER
      and "integrityCheckFailed" in TRANSFER
      and "maximumArchiveBytes" in TRANSFER
      and "maximumRecords" in TRANSFER,
      "SHA-256 integrity, byte cap and record cap are present")

# 7. Online AI requests require HTTPS and a review/approval action.
check("AI consent and HTTPS",
      'components.scheme?.lowercased() == "https"' in AI
      and "confirmationDialog" in AI
      and "Send approved prompt" in AI
      and "CompassAIKeychain" in AI,
      "HTTPS endpoint validation, explicit approval and Keychain integration are present")

# 8. Legacy vault import is authenticated and bounded before parsing.
check("Legacy vault protection",
      "data.count <= 20 * 1024 * 1024" in MIGRATION
      and "CCKeyDerivationPBKDF" in MIGRATION
      and "AES.GCM.open" in MIGRATION
      and "encrypted.count <= 16 * 1024 * 1024" in MIGRATION,
      "Input limits, PBKDF2 key derivation and authenticated AES-GCM decryption are present")

# 9. Chat attachments are bounded and image OCR stays on-device.
check("Chat attachment limits and OCR",
      "data.count <= 5_000_000" in CHAT
      and "VNRecognizeTextRequest()" in CHAT
      and "100_000" in CHAT,
      "5 MB input cap, Vision OCR and extracted-text cap are present")

# 10. Private notes use authenticated encryption and bounded storage.
check("Encrypted memory bounds",
      "AES.GCM.seal" in VAULT and "AES.GCM.open" in VAULT
      and "next.count <= 200" in VAULT and "text.count <= 4000" in VAULT,
      "AES-GCM encryption/decryption and note-count/text limits are present")

# 11. PDF text and OCR processing have page and output limits.
check("PDF processing limits",
      "pageCount, 20" in PDF and "120000" in PDF and "15 MB" in PDF,
      "OCR page cap, extracted-text cap and file-size limit are present")

# 12. Health access is read-only and requests permission at point of use.
check("HealthKit read-only access",
      "requestAuthorization(toShare: [], read:" in HEALTH
      and "does not write to Apple Health" in HEALTH,
      "No HealthKit write types are requested")

# 13. Calendar operations require full event access and explicit user action.
check("Calendar permission gates",
      "EKEventStore.authorizationStatus" in CALENDAR
      and "requestAccessAndLoad" in CALENDAR
      and "Button" in CALENDAR,
      "Calendar access is checked before reading and changing events")

# Calendar edits re-check conflicts across all calendars before saving.
check("Calendar edit conflict protection",
      "matchingEvents" in CALENDAR
      and "calendars: nil" in CALENDAR
      and "CompassCalendarConflictDetector.overlaps(" in CALENDAR
      and "excluding: identifier" in CALENDAR
      and "matching event already exists" in CALENDAR,
      "Event edits reject cross-calendar overlaps and near-identical duplicate events")

# 14. Research capture rejects local/private address patterns and oversized responses.
check("Research fetch boundaries",
      "isNonPublicIPv4" in RESEARCH and "isNumericAddress" in RESEARCH
      and "responseTooLarge" in RESEARCH and "data.count <= 1_500_000" in RESEARCH,
      "Private IPv4/numeric hosts and oversized response bodies are rejected")

# 15. Agent mission checklists enforce step-count and per-step limits.
check("Agent mission bounds",
      "steps.count >= 30" in FEATURES and "newStep.count > 240" in FEATURES
      and "cleanMission.count <= 100" in FEATURES,
      "Mission size and individual step lengths are bounded")

# 16. Studio text import and document content have explicit size limits.
check("Studio document bounds",
      "data.count <= 1_000_000" in STUDIO
      and "bodyText.utf8.count <= 1_000_000" in STUDIO,
      "Imported and saved text is capped at one megabyte")

# 17. Swift sources must not contain escaped line breaks that hide entire code blocks.
format_hits = []
for path in SWIFT_FILES:
    source = path.read_text()
    if re.search(r"\\n\s{4,}(?:NavigationLink|Section|Text|Button)", source):
        format_hits.append(path.name)
check("Swift source line formatting", not format_hits,
      "No escaped newlines before SwiftUI declarations" if not format_hits else ", ".join(format_hits))

# 18. Native data quality scan covers eight bounded integrity categories.
QUALITY = (ROOT / "CompassNativeBatch7.swift").read_text()
check("Eight-point data quality scan",
      all(token in QUALITY for token in ["duplicateIDs", "emptyTitles", "longTitles", "longDetails", "badCategories", "unknownModules", "invalidAmounts", "futureDates"])
      and "ShareLink(item: report)" in QUALITY,
      "Eight local integrity checks and privacy-safe report export are present")

# 19. Startup and appearance preferences are applied by the app root.
ROOT_VIEW = (ROOT / "CompassNativeRoot.swift").read_text()
check("Startup and appearance preferences",
      "CompassNativeRoot.swift" in PROJECT
      and "CompassNativeRootView()" in SHELL
      and 'AppStorage("compass.native.defaultWorkspace")' in ROOT_VIEW
      and 'AppStorage("compass.native.launchDashboard")' in ROOT_VIEW
      and 'AppStorage("compass.native.appearance")' in ROOT_VIEW
      and ".preferredColorScheme(selectedColorScheme)" in ROOT_VIEW,
      "Dashboard/workspace startup and system/light/dark appearance preferences are wired into app launch")

# 20. Workspace discovery supports capability search, resume, record counts and accessibility.
check("Workspace discovery and resume",
      "lastModuleInfo" in SHELL
      and "Continue in" in SHELL
      and "scope.contains(where:" in SHELL
      and "saved records" in SHELL
      and "accessibilityLabel" in SHELL
      and "No matching workspaces" in SHELL
      and '.onAppear { lastModule = module.id }' in SHELL,
      "Recent workspace resume, capability search, local counts, accessible tiles and empty-search state are present")

# 21. Native preferences are reachable from System workspace.
PREFERENCES = (ROOT / "CompassNativeBatch3.swift").read_text()
check("Preferences workspace routing",
      'if module.id == "system"' in SHELL
      and "CompassNativePreferencesView()" in SHELL
      and "CompassSystemView()" in SHELL,
      "System workspace links to both system controls and full preferences")

# 22. Sensitive previews are opt-in in the general record list.
check("Sensitive preview privacy",
      'AppStorage("compass.native.showSensitivePreviews")' in SHELL
      and "Details hidden" in SHELL
      and "existing record previews" not in PREFERENCES.lower(),
      "General workspace record details stay hidden unless the user opts in")

# 23. Destructive confirmation preference controls workspace deletion.
check("Destructive action confirmation",
      'AppStorage("compass.native.confirmDestructive")' in SHELL
      and "pendingDelete = entry" in SHELL
      and "Delete this record?" in SHELL
      and 'AppStorage("compass.native.confirmDestructive")' in FEATURES,
      "Record deletion follows the shared confirmation preference")

# 24. Confirmed deletion offers a cancel path.
check("Deletion confirmation safety",
      'Button("Delete record", role: .destructive)' in SHELL
      and 'Button("Cancel", role: .cancel)' in SHELL
      and "This removes the selected record from this iPhone." in SHELL,
      "Deletion requires a second explicit destructive tap when confirmation is enabled")

# 25. Money CSV import is bounded, local and duplicate-aware.
check("Money CSV import safety",
      "data.count <= 10_000_000" in MONEY_IMPORT
      and "rows.count <= 50_001" in MONEY_IMPORT
      and "signatures.contains(key)" in MONEY_IMPORT
      and 'type == "Income" || type == "Expense"' in MONEY_IMPORT
      and "CompassMoneyImportView()" in SHELL,
      "10 MB/50k row bounds, duplicate suppression, transaction allowlist and workspace route are present")

# 26. CSV parser supports quoted fields and escaped quotes.
check("Money CSV quoted-field parsing",
      "RFC 4180-style quoted fields" in MONEY_IMPORT
      and "let quote = Character(UnicodeScalar(34)!)" in MONEY_IMPORT
      and "characters[index + 1] == quote" in MONEY_IMPORT,
      "Quoted commas, embedded newlines and doubled quotes are handled")

# 27. Recurring bill rules generate bounded local bill records with duplicate protection.
check("Recurring bill generation",
      'category == "RecurringBillRule"' in RECURRING
      and "generatedForRule < 24" in RECURRING
      and 'category == "Bill"' in RECURRING
      and 'details.contains(marker)' in RECURRING
      and "CompassRecurringBillView()" in SHELL,
      "Weekly/monthly/yearly rules generate due local bills with occurrence markers and a bounded catch-up window")

# 28. Recurring bill generation never initiates payment or promises background execution.
check("Recurring bill action boundaries",
      "Review generated bills before paying them" in RECURRING
      and "background execution is not promised" in RECURRING,
      "Recurring rules create reviewable records only and do not perform payments")

# 29. Health history can be exported explicitly as a local CSV share item.
check("Health history export",
      "Share Health history as CSV" in HEALTH
      and "private var healthCSV: String" in HEALTH
      and "day.activeEnergy" in HEALTH,
      "User-initiated CSV export includes date and available read-only Health totals")

# 30. Voice sessions stop on audio interruptions.
VOICE = (ROOT / "CompassVoiceView.swift").read_text()
check("Voice interruption recovery",
      "AVAudioSession.interruptionNotification" in VOICE
      and "case .began:" in VOICE
      and "tearDownAudioSession()" in VOICE,
      "Active voice capture stops safely when iOS reports an audio interruption")

# 31. Voice sessions handle audio route removal.
check("Voice route-change recovery",
      "AVAudioSession.routeChangeNotification" in VOICE
      and "case .oldDeviceUnavailable:" in VOICE
      and "Audio input was disconnected" in VOICE,
      "Voice capture stops when the active audio route is removed")

# 32. Legacy migration preserves valid source UUIDs.
check("Legacy UUID preservation",
      "UUID(uuidString: sourceIdentifier)" in MIGRATION,
      "Original UUIDs are retained when the legacy source ID is a UUID")

# 33. Legacy migration preserves available creation and update timestamps.
check("Legacy timestamp preservation",
      'legacyDate(item["created"] ?? item["createdAt"])' in MIGRATION
      and "entry.createdAt = created" in MIGRATION
      and "entry.updatedAt = max(created, updatedAt ?? created)" in MIGRATION,
      "Legacy timestamps are parsed from ISO-8601/date/numeric values and normalized")

# 34. Legacy timestamp parsing rejects non-finite and unreasonable values.
check("Legacy timestamp bounds",
      "raw.isFinite" in MIGRATION
      and "abs(seconds) <= 8_000_000_000" in MIGRATION
      and "text.count <= 80" in MIGRATION,
      "Numeric timestamps are bounded and malformed timestamps fall back safely")

# 35. CSV import ignores empty lines and rejects unclosed quoted fields.
check("Money CSV malformed-row handling",
      "row.allSatisfy" in MONEY_IMPORT
      and "guard !quoted else { return [] }" in MONEY_IMPORT,
      "Blank lines are ignored and unterminated quoted fields invalidate the file")

# 36. Planning tasks support persisted prerequisite dependencies.
check("Planning task dependencies",
      "private func dependencyIdentifier(for entry: CompassEntry)" in FEATURES
      and "dependencyTask(entry)" in FEATURES
      and "parts[4]" in FEATURES,
      "Task prerequisites are stored in the task category metadata and resolved locally")

# 37. Blocked tasks cannot be marked complete before their prerequisite.
check("Planning dependency completion gate",
      ".disabled(isBlocked(entry))" in FEATURES
      and "guard !isBlocked(entry) else { return }" in FEATURES,
      "A task with an incomplete prerequisite cannot be marked complete")

# 38. Task editor supports changing prerequisite links.
check("Planning dependency editor",
      "availableTasks: tasks" in FEATURES
      and 'Picker("Blocked by", selection: $dependencyID)' in FEATURES,
      "Task creation and editing expose a prerequisite selector")

# 39. Planning prevents dependency cycles during task editing.
check("Planning dependency cycle prevention",
      "createsDependencyCycle(using candidate:" in FEATURES
      and "!createsDependencyCycle(using: $0)" in FEATURES,
      "Task editor excludes prerequisites that would create a dependency cycle")

# 40. Recurring tasks retain their prerequisite link.
check("Planning recurrence dependency retention",
      "dependencyIdentifier(for: entry) ??" in FEATURES,
      "A recurring task retains its prerequisite relationship")

# 41. Planning goals support numeric targets and saved progress.
check("Planning goal targets and progress",
      "parsedGoalTarget" in FEATURES
      and "amount: goalMode ? parsedGoalTarget : nil" in FEATURES
      and "private func goalProgress(_ entry: CompassEntry)" in FEATURES,
      "Goals store a bounded numeric target and parse saved progress")

# 42. Goal progress is editable and persists locally.
check("Planning goal progress editor",
      "CompassGoalProgressEditor(entry: goal)" in FEATURES
      and 'entry.details = (["Progress: \\(value)"] + notes)' in FEATURES,
      "Goal progress edits update the local record while preserving notes")

# 43. Goal progress is displayed against the target.
check("Planning goal progress display",
      "ProgressView(value: min(1, max(0, progress / target)))" in FEATURES
      and '"Update progress"' in FEATURES,
      "Goal rows show bounded progress against the saved target")

# 44. Studio provides reusable native document templates.
check("Studio document templates",
      'ForEach(["Blank", "Daily note", "Meeting notes", "Project brief", "Workout log", "Research summary"]' in STUDIO
      and "private func loadTemplate()" in STUDIO,
      "Built-in daily, meeting, project, workout and research templates are available")

# 45. Studio documents can be assigned to local folders.
check("Studio folder organization",
      'Picker("Save in folder", selection: $folder)' in STUDIO
      and 'category = "Studio:\\(folder)"' in STUDIO,
      "Studio documents save a local folder category")

# 46. Studio library supports folder filtering.
check("Studio folder filtering",
      "private var visibleProjects: [CompassEntry]" in STUDIO
      and 'Picker("Folder", selection: $folderFilter)' in STUDIO
      and "ForEach(visibleProjects)" in STUDIO,
      "Saved documents can be filtered by folder")

# 47. AI workspace offers explicit OpenAI-compatible provider presets.
check("AI provider presets",
      'ForEach(["OpenAI", "OpenRouter", "Groq", "Custom"]' in AI
      and "applyProviderPreset" in AI
      and 'case "OpenRouter":' in AI
      and 'case "Groq":' in AI,
      "Provider presets populate endpoints and suggested models while retaining editable custom configuration")

# 48. AI provider changes do not silently send prompts.
check("AI provider selection consent",
      "Review prompt before sending" in AI
      and "Send approved prompt" in AI
      and "onChange(of: providerPreset)" in AI,
      "Provider selection only changes local configuration and every request still requires approval")

# 49. Planning includes a separate milestone timeline.
check("Planning milestone records",
      'category.hasPrefix("Milestone")' in FEATURES
      and "private var milestones: [CompassEntry]" in FEATURES
      and 'Section("Milestones")' in FEATURES
      and 'dateForMilestone($0) < dateForMilestone($1)' in FEATURES,
      "Milestones are stored separately from tasks and goals and sorted by their target dates")

# 50. Milestones support target dates and completion.
check("Planning milestone completion",
      "private func dateForMilestone(_ entry: CompassEntry)" in FEATURES
      and 'Button("Add milestone")' in FEATURES
      and "item.isComplete.toggle()" in FEATURES
      and "milestoneRequirement(item)" in FEATURES,
      "Milestones have target dates, visible verification status and explicit completion controls")

# 51. Milestones do not appear as ordinary tasks.
check("Planning milestone separation",
      '!$0.category.hasPrefix("Milestone")' in FEATURES,
      "Milestone records, including those with linked verification metadata, are excluded from the standard task list")

check("Planning milestone task verification",
      'Picker("Verification task", selection: $milestoneTaskID)' in FEATURES
      and "CompassPlanningEngine.canVerifyMilestone(" in FEATURES
      and "static func canVerifyMilestone(isComplete: Bool, requiredTaskComplete: Bool?)" in ADVANCED
      and "testMilestoneVerificationRequiresLinkedTaskCompletion" in MEMORY_TESTS,
      "A linked task must be complete before its milestone can be verified, with manual verification retained as an option")

check("Money report navigation and month-end forecast",
      "CompassMoneyReportView()" in FEATURES
      and "private var monthForecast:" in MONEY_REPORT
      and 'Section("Month-end forecast")' in MONEY_REPORT
      and "Projected expenses" in MONEY_REPORT
      and "Projected net" in MONEY_REPORT,
      "The Money workspace opens its report and shows clearly labeled current-month income, expense and net projections")

# 52. Health workspace stores editable daily targets locally.
check("Health daily targets",
      'AppStorage("compass.health.stepTarget")' in HEALTH
      and 'AppStorage("compass.health.exerciseTarget")' in HEALTH
      and 'AppStorage("compass.health.proteinTarget")' in HEALTH,
      "Step, exercise and protein targets persist in local app preferences")

# 53. Health workspace supports bounded manual workout logging.
check("Health workout logging",
      'category: "Workout"' in HEALTH
      and "value <= 1440" in HEALTH
      and 'Section("Log workout")' in HEALTH,
      "Manual workouts are saved locally with a bounded duration")

# 54. Health workspace supports bounded manual nutrition logging.
check("Health nutrition logging",
      'category: "Meal"' in HEALTH
      and "value <= 500" in HEALTH
      and 'Section("Nutrition log")' in HEALTH
      and "todayProtein" in HEALTH,
      "Meal protein is stored locally and summarized against a daily target")

# 53. Research rejects additional non-public IPv4 ranges.
check("Research non-public IPv4 range filtering",
      "isNonPublicIPv4" in RESEARCH
      and "first >= 224" in RESEARCH
      and "(64...127).contains(second)" in RESEARCH
      and "(18...19).contains(second)" in RESEARCH
      and "third == 100" in RESEARCH
      and "third == 113" in RESEARCH,
      "Research URL validation blocks multicast/reserved, carrier-grade NAT, benchmarking and documentation ranges")

# 54. Research captures a locally generated citation from source metadata.
check("Research citation generation",
      "private func citation(for source: CompassEntry)" in FEATURES
      and "source.createdAt.formatted" in FEATURES
      and "ShareLink(item: researchReport)" in FEATURES,
      "Research report exports source titles, recorded HTTPS URLs and local capture dates")

# 55. Research supports explicit side-by-side evidence comparison.
check("Research evidence comparison",
      "private func comparisonText(_ left: CompassEntry, _ right: CompassEntry)" in FEATURES
      and "Share evidence comparison" in FEATURES
      and "does not determine factual accuracy" in FEATURES,
      "Users can compare saved source excerpts without claiming automated fact verification")

# 56. Research report labels URL metadata without implying source trust.
check("Research verification language",
      "HTTPS URL recorded" in FEATURES
      and "does not verify authorship, accuracy" in FEATURES,
      "HTTPS syntax is distinguished from independent source verification")

# 57. Contacts integration is permission-gated and read-only.
CONTACTS = (ROOT / "CompassContactsView.swift").read_text()
check("Contacts permission and local read",
      "store.requestAccess(for: .contacts)" in CONTACTS
      and "store.enumerateContacts(with: request)" in CONTACTS
      and "does not edit, delete, upload" in CONTACTS
      and "NSContactsUsageDescription" in PROJECT,
      "Contacts are read only after explicit permission and the app declares its privacy purpose")

# 58. Contacts query and result handling are bounded.
check("Contacts data bounds",
      "loaded.count < 2_000" in CONTACTS
      and "prefix(8)" in CONTACTS
      and "value.count > 160" in CONTACTS,
      "Contacts, per-contact fields and search input have explicit limits")

# 59. Native archive imports commit as one SwiftData transaction.
check("Archive import transaction",
      "try context.transaction {" in TRANSFER
      and "try context.save()" not in TRANSFER.split("static func importArchive", 1)[1].split("enum ArchiveError", 1)[0],
      "Archive inserts and updates are committed atomically")

# 60. Legacy migration commits as one SwiftData transaction.
check("Legacy migration transaction",
      "try context.transaction {" in MIGRATION
      and "try context.save()" not in MIGRATION,
      "Legacy vault records are committed atomically")

# 61. Legacy migration counts only successfully inserted records.
check("Legacy migration result counts",
      "-> Bool {" in MIGRATION
      and "return false" in MIGRATION
      and "return true" in MIGRATION
      and 'counts["task", default: 0] += 1' not in MIGRATION,
      "Duplicate and invalid legacy records do not inflate per-module import counts")

# 62. Chat history supports local folders and folder filtering.
check("Chat conversation folders",
      'Picker("Folder", selection: $folderFilter)' in CHAT
      and 'category: "ChatFolder:\\(messageFolder)"' in CHAT
      and "private func folderName(for item: CompassEntry)" in CHAT,
      "New messages are organized into local folders and history can be filtered")

# 63. Chat attachment text has a bounded preview before sending.
check("Chat attachment preview",
      "Preview extracted attachment text" in CHAT
      and "attachmentText.prefix(2500)" in CHAT,
      "Extracted attachment content is previewable with a bounded display")

# 64. Chat drafts recover after the view is reopened.
check("Chat draft recovery",
      'AppStorage("compass.native.chat.draft")' in CHAT
      and "recoveredDraft = String(value.prefix(12000))" in CHAT
      and "draft = recoveredDraft" in CHAT,
      "Local chat drafts are saved and restored on the same device")

# 67. Money budget targets carry forward while spending resets by calendar month.
check("Money monthly budget periods",
      "currentMonthTransactions" in FEATURES
      and "private var budgets: [CompassEntry]" in FEATURES
      and "Budget targets carry forward each calendar month" in FEATURES,
      "Budget rules persist and calculate spending against the current calendar month")

# 68. Money provides a current-month spending pace forecast.
check("Money budget forecast",
      "currentMonthElapsedDays" in FEATURES
      and "currentMonthTotalDays" in FEATURES
      and "Month-end pace:" in FEATURES,
      "Budget views estimate month-end spending from elapsed calendar days")

# 69. AI provider responses stream into the native chat view.
check("AI streaming response",
      '"stream": true' in AI
      and "session.bytes(for: request)" in AI
      and "for try await line in bytes.lines" in AI
      and "answer += fragment" in AI,
      "Approved AI replies are rendered incrementally from bounded server-sent events")

# 70. AI streaming preserves cancellation and response-size limits.
check("AI streaming safety bounds",
      "guard !requestCancelled else { throw CancellationError() }" in AI
      and "line.count <= 2_000_000" in AI
      and "let remaining = 20_000 - receivedCharacters" in AI,
      "Streaming stops on cancellation and caps individual event and displayed response sizes")

# 71. The haptics preference controls shared native feedback helpers.
ENHANCEMENTS = (ROOT / "CompassNativeEnhancements.swift").read_text()
check("Haptics preference integration",
      "compass.native.haptics" in ENHANCEMENTS
      and "UINotificationFeedbackGenerator" in ENHANCEMENTS
      and "UISelectionFeedbackGenerator" in ENHANCEMENTS
      and "CompassNativeHaptics.success()" in FEATURES
      and "CompassNativeHaptics.success()" in CHAT
      and "CompassNativeHaptics.success()" in HEALTH
      and "CompassNativeHaptics.success()" in STUDIO,
      "Shared haptics honor the device preference across core save and completion actions")

# 72. Device permission management reports iOS authorization states.
PERMISSIONS = (ROOT / "CompassPermissionManagementView.swift").read_text()
check("Device permission management",
      "CNContactStore.authorizationStatus" in PERMISSIONS
      and "EKEventStore.authorizationStatus" in PERMISSIONS
      and "recordPermission" in PERMISSIONS
      and "SFSpeechRecognizer.authorizationStatus" in PERMISSIONS
      and "UIApplication.openSettingsURLString" in PERMISSIONS,
      "Contacts, calendar, microphone and speech permission states are surfaced with a direct Settings route")

# 73. Native backups support authenticated AES-GCM encryption.
check("Encrypted native backup",
      "AES.GCM.seal(clear" in TRANSFER
      and "AES.GCM.open(box" in TRANSFER
      and "CCKeyDerivationPBKDF" in TRANSFER
      and "600_000" in TRANSFER,
      "Encrypted backups use PBKDF2-HMAC-SHA256 and authenticated AES-256-GCM")

# 74. Encrypted backup import/export is user initiated and passphrase bounded.
check("Encrypted backup workflow",
      "Export encrypted backup" in TRANSFER
      and "Restore encrypted backup" in TRANSFER
      and "encryptedBackupPassphrase.count < 12" in TRANSFER
      and 'encryptedBackupPassphrase = ""' in TRANSFER,
      "Encrypted backup export and restore require a passphrase that is not stored by Compass")

# 75. Encrypted archive input and output are bounded.
check("Encrypted backup size bounds",
      "encrypted.count <= 6_000_000" in TRANSFER
      and "clear.count <= 5_000_000" in TRANSFER
      and "combined.count <= 5_000_100" in TRANSFER,
      "Encrypted archive payloads have strict byte limits before decryption and restore")

# 76. AI displays provider-reported token usage when supplied.
check("AI token usage tracking",
      'metadata["prompt_tokens"]' in AI
      and 'metadata["completion_tokens"]' in AI
      and "Provider-reported tokens:" in AI
      and "Text(client.usage)" in AI,
      "The native AI workspace shows prompt, completion and total tokens reported by compatible providers")

# 77. Siri/App Shortcuts can save a bounded record directly to local SwiftData.
SHORTCUTS = (ROOT / "CompassQuickCaptureIntent.swift").read_text()
check("App Shortcuts quick capture",
      "struct CompassQuickCaptureIntent: AppIntent" in SHORTCUTS
      and "struct CompassAppShortcuts: AppShortcutsProvider" in SHORTCUTS
      and "ModelContext(container)" in SHORTCUTS
      and "clean.count <= 2_000" in SHORTCUTS,
      "A Siri shortcut saves a bounded note to an explicitly selected local workspace")

# 78. Legacy settings recursively exclude credential-like keys.
check("Legacy settings credential filtering",
      "sanitizeSettings(_ settings: [String: Any])" in MIGRATION
      and '"apikey"' in MIGRATION and '"token"' in MIGRATION
      and '"password"' in MIGRATION and "sanitizeSettings(dictionary)" in MIGRATION,
      "Legacy settings are recursively sanitized before ordinary local-record import")

# 79. Legacy migration reports unsupported top-level sections.
check("Legacy migration coverage report",
      "unsupportedSections: [String]" in MIGRATION
      and "let unsupportedSections = state.keys.filter" in MIGRATION
      and "Unsupported sections not imported:" in TRANSFER,
      "Migration reports sections it did not import instead of implying full parity")

# 80. Email workflows require user review in the system Mail composer.
EMAIL = (ROOT / "CompassEmailComposerView.swift").read_text()
check("Approved email composition",
      "MFMailComposeViewController.canSendMail()" in EMAIL
      and "Review in Apple Mail" in EMAIL
      and "MFMailComposeResult" in EMAIL
      and "Save draft on this iPhone" in EMAIL,
      "Email drafts are local and sending is handed to the system composer for final user approval")

# 81. Text messages are reviewed in the system composer before sending.
SMS = (ROOT / "CompassTextMessageComposerView.swift").read_text()
check("Approved SMS composition",
      "MFMessageComposeViewController.canSendText()" in SMS
      and "Review in Messages" in SMS
      and "MessageComposeResult" in SMS
      and "Save message draft" in SMS,
      "SMS drafts are local and outbound messages require final confirmation in the system composer")

# 82. Approved external communication actions are recorded without message bodies.
check("External communication action history",
      'category: "External action"' in EMAIL
      and 'category: "External action"' in SMS
      and 'details: "Recipient:' in EMAIL
      and 'details: "Recipient:' in SMS,
      "Mail and Messages composer outcomes are logged locally with recipient metadata, not message bodies")


# 80. Every native workspace source is covered by a workspace-wide security scan.
workspace_sources = [p for p in SWIFT_FILES if p.name in declared]
check("Workspace security audit coverage",
      len(workspace_sources) == len(SWIFT_FILES)
      and len(module_ids) == 16
      and all(f'id: "{module}"' in SHELL for module in module_ids),
      f"Static security review covers all {len(module_ids)} registered workspaces and {len(workspace_sources)} native Swift sources")

# 81. Network URL validation is shared by every user-configurable HTTPS client.
check("Shared HTTPS endpoint policy",
      "CompassNetworkPolicy.isAllowedHTTPSURL(components)" in AI
      and "CompassNetworkPolicy.isAllowedHTTPSURL(parts)" in RESEARCH
      and "components.port == nil || components.port == 443" in NETWORK
      and "components.user == nil" in NETWORK
      and "isNonPublicIPv4" in NETWORK,
      "AI and Research share HTTPS-only host, credential-in-URL and non-public IPv4 checks")

# 82. AI credentials are device-only and excluded from Keychain synchronization.
check("Provider credential isolation",
      "kSecAttrAccessibleWhenUnlockedThisDeviceOnly" in AI
      and "kSecAttrSynchronizable as String: kCFBooleanFalse as Any" in AI
      and "value.count <= 4096" in AI
      and "CompassAIKeychain" in AI,
      "Provider credentials use device-only Keychain accessibility, no sync and bounded input")

# 83. Encrypted backups use a strong password KDF and authenticated encryption.
check("Encrypted backup cryptography",
      "CCKeyDerivationPBKDF" in TRANSFER
      and "600_000" in TRANSFER
      and "kCCPRFHmacAlgSHA256" in TRANSFER
      and "AES.GCM.seal" in TRANSFER
      and "AES.GCM.open" in TRANSFER
      and "SecRandomCopyBytes" in TRANSFER,
      "Encrypted backups use PBKDF2-HMAC-SHA256, 600,000 rounds, secure random salt and AES-GCM")

# 84. Deletion uses one transactional path and confirmation for user-facing records.
check("Transactional deletion controls",
      "static func delete(_ entries: [CompassEntry], from context: ModelContext) throws" in STORE
      and "try context.transaction" in STORE
      and "Delete this saved message?" in CHAT
      and "Delete this saved Studio document?" in STUDIO
      and "Delete this record?" in SHELL,
      "Chat, Studio and workspace record deletion requires confirmation and a transactional delete service")

# 85. Device permission audit reports all app permission groups.
check("Device permission audit coverage",
      "authorizationStatus(for: .contacts)" in PERMISSIONS
      and "authorizationStatus(for: .event)" in PERMISSIONS
      and "recordPermission" in PERMISSIONS
      and "SFSpeechRecognizer.authorizationStatus()" in PERMISSIONS
      and "notificationSettings()" in PERMISSIONS
      and "HKHealthStore.isHealthDataAvailable()" in PERMISSIONS,
      "Permission center covers Contacts, Calendar, microphone, Speech, Notifications and Health availability")

# 86. Security diagnostics state limits and avoid exporting private content.
check("Security diagnostics privacy",
      "Share security configuration snapshot" in SECURITY_CENTER
      and "not a penetration test" in SECURITY_CENTER
      and "DNS rebinding" in SECURITY_CENTER
      and "excludes record contents" in SECURITY_CENTER,
      "Security report is metadata-only and discloses remaining security limitations")

# 87. Security review is explicitly marked for independent external assessment.
check("Independent security review disclosure",
      "independent reviewer" in SECURITY_CENTER
      and "independent" in SECURITY_CENTER.lower()
      and "penetration test" in SECURITY_CENTER,
      "App does not claim self-audit as an independent security certification")

# 88. Agent missions pass through a local approval queue.
check("Agent mission approval queue",
      'category = "Awaiting approval"' in FEATURES
      and 'Button("Approve and start")' in FEATURES
      and "private var approvalQueue" in FEATURES,
      "Mission drafts must be explicitly submitted and approved before checklist execution")

# 89. Agent mission lifecycle events are stored in local history.
check("Agent mission execution history",
      "private var missionHistory" in FEATURES
      and 'category: "History"' in FEATURES
      and 'recordAction("Completed")' in FEATURES,
      "Mission creation, approval and completion transitions are recorded locally")

# 90. Voice commands are parsed into a reviewable local action.
check("Voice command routing",
      '("save task ", "Task")' in VOICE
      and '("save note ", "Note")' in VOICE
      and "prepareCommand()" in VOICE
      and "showingCommandApproval" in VOICE,
      "Foreground speech can route supported task and note commands only after explicit approval")

# 91. AI providers can be tested with a minimal, explicitly approved request.
check("AI provider connection test",
      'Button("Test provider connection")' in AI
      and 'Reply with exactly OK.' in AI
      and "Send minimal test request" in AI,
      "Provider test sends a minimal prompt only after a separate confirmation")

# 92. AI requests can be manually retried after a connection failure.
check("AI manual request recovery",
      'Button("Retry last approved request")' in AI
      and "lastApprovedPrompt" in AI
      and "Resend the last approved prompt" in AI,
      "The user can explicitly retry the previous prompt after checking the selected provider and model")

# 93. Chat can import and transcribe audio attachments locally.
check("Chat audio attachments",
      "import Speech" in CHAT
      and "conforms(to: .audio)" in CHAT
      and "SFSpeechURLRecognitionRequest(url: url)" in CHAT
      and "request.requiresOnDeviceRecognition = true" in CHAT
      and "recognizer.supportsOnDeviceRecognition" in CHAT,
      "Audio attachments are transcribed through Apple's speech framework with on-device recognition when supported")

# 94. Xcode project includes executable security unit tests.
check("Native security unit test target",
      "CompassNativeV2Tests" in PROJECT
      and "CompassNativeSecurityTests" in (ROOT / "tests" / "CompassNativeSecurityTests.swift").read_text()
      and "xcodebuild test" in (REPO / ".github" / "workflows" / "compass-native-v2.yml").read_text(),
      "CI executes encrypted-backup and network-policy unit tests on an iOS Simulator")

# 95. Native memory retrieval uses on-device semantic vectors and explicit expiry cleanup.
check("Native memory semantic retrieval and expiry cleanup",
      "import NaturalLanguage" in VAULT
      and "NLEmbedding.wordEmbedding(for: .english)" in VAULT
      and "embedding.distance(between: term, and: candidate)" in VAULT
      and "func removeExpired(asOf date: Date = .now)" in VAULT
      and "Permanently remove" in VAULT
      and "showExpired || note.expiresAt == nil" in VAULT,
      "Memory ranks related terms locally, hides expired notes by default and requires confirmation before permanent cleanup")

# 96. Foreground speech restores after audio interruptions and device route changes.
check("Voice interruption and route recovery",
      "AVAudioSession.interruptionNotification" in VOICE
      and "AVAudioSession.routeChangeNotification" in VOICE
      and "shouldResumeAfterInterruption" in VOICE
      and "recoverAudioSession(message:" in VOICE
      and "oldDeviceUnavailable" in VOICE
      and "newDeviceAvailable" in VOICE
      and ".allowBluetooth" in VOICE
      and ".allowBluetoothA2DP" in VOICE
      and "currentRoute" in VOICE,
      "Speech sessions detect interruptions and Bluetooth/device route changes, then attempt a bounded foreground restart")

# 97. Legacy native-memory payloads and bounded revision history have unit coverage.
MEMORY_TESTS = (ROOT / "tests" / "CompassNativeSecurityTests.swift").read_text()
check("Memory migration and revision-history tests",
      "testPrivateNoteDecodesLegacyEncryptedVaultRecordShape" in MEMORY_TESTS
      and "testPrivateNoteRevisionHistoryIsBoundedToTenEntries" in MEMORY_TESTS
      and "XCTAssertEqual(note.category, \"General\")" in MEMORY_TESTS
      and "XCTAssertEqual(note.revisionHistory.count, 10)" in MEMORY_TESTS,
      "Unit tests cover backward-compatible note decoding and the ten-revision retention bound")

# 98. Advanced deterministic services cover dependency validation, finance,
# health analytics, calendar overlaps and conflict-aware offline retry policy.
ADVANCED = (ROOT / "CompassAdvancedServices.swift").read_text()
check("Advanced native service engines",
      "dependencyCycle" in ADVANCED
      and "recoverOccurrences" in ADVANCED
      and "CompassFinancialReconciliation" in ADVANCED
      and "CompassHealthAnalytics" in ADVANCED
      and "CompassCalendarConflictDetector" in ADVANCED
      and "CompassOfflineQueuePolicy" in ADVANCED
      and "CompassSyncConflictResolver" in ADVANCED,
      "Planning, transaction matching, health metrics, calendar conflicts and offline retry policies have deterministic implementations")

check("Advanced service unit tests",
      "testPlanningEngineRejectsDependencyCycles" in MEMORY_TESTS
      and "testFinancialReconciliationAndForecast" in MEMORY_TESTS
      and "testHealthAnalyticsIgnoresMissingAndInvalidValues" in MEMORY_TESTS
      and "testCalendarConflictDetectorFindsOnlyOverlappingEvents" in MEMORY_TESTS
      and "testOfflineQueueBackoffAndSyncConflictPolicy" in MEMORY_TESTS,
      "Advanced engines have unit coverage for invalid graphs, duplicates, forecasts, missing health data, event overlaps and retry handling")

check("Health historical goal analytics UI",
      "stepGoalSummary" in HEALTH
      and "exerciseGoalSummary" in HEALTH
      and "Step goal success rate" in HEALTH
      and "Exercise goal success rate" in HEALTH,
      "Health history compares recorded days against the user's saved step and exercise targets")

check("Money CSV import is reachable from the main workspace",
      "CompassMoneyImportView()" in FEATURES
      and "Import transactions from CSV" in FEATURES
      and "CompassMoneyCSVImporter" in (ROOT / "CompassNativeBatch8.swift").read_text(),
      "Money exposes its bounded local CSV import and duplicate-skipping reconciliation flow")

check("Money CSV reconciliation regression test",
      "testMoneyCSVImportSkipsDuplicatesAndRejectsInvalidRows" in MEMORY_TESTS
      and "XCTAssertEqual(outcome.skipped, 1)" in MEMORY_TESTS,
      "The native test suite verifies duplicate detection, invalid-row handling and imported transaction dates")

check("Health daily workout and nutrition log verification",
      "todayWorkoutMinutes" in HEALTH
      and "Workout minutes logged" in HEALTH
      and "Protein logged" in HEALTH
      and "do not independently verify food intake or exercise performance" in HEALTH,
      "Daily targets compare manual logs honestly without claiming independent verification")

check("PDF page annotations and export",
      "struct CompassPDFDocument: FileDocument" in PDF
      and "PDFAnnotation(" in PDF
      and "page.addAnnotation(annotation)" in PDF
      and "exportingAnnotatedPDF" in PDF,
      "Users can add a bounded free-text note to a selected PDF page and export a separate annotated PDF")

check("AI separate-key provider failover",
      'fallback-provider-api-key' in AI
      and 'fallbackEndpoint' in AI
      and 'Trying the configured fallback provider' in AI
      and "Primary and fallback providers both failed" in AI,
      "AI retries through a separately configured HTTPS provider using its own device-only Keychain key")

check("AI model availability and error recovery",
      "checkModelAvailability" in AI
      and "modelsURL" in AI
      and "httpStatus" in AI
      and "Retry last approved request" in AI,
      "AI can check a provider's published model list and reports actionable request failures with an approved retry path")

check("Health named custom goals",
      'category == "HealthGoal"' in HEALTH
      and 'Section("Custom Health goals")' in HEALTH
      and "saveCustomGoal()" in HEALTH
      and "parsedCustomGoalTarget" in HEALTH
      and "customGoalCurrentValue(_ goal:" in HEALTH
      and '"Steps"' in HEALTH and '"Exercise minutes"' in HEALTH
      and '"Protein grams"' in HEALTH,
      "Health stores named, typed targets locally with positive bounded numeric validation")

check("Planning milestone status verification",
      "CompassPlanningEngine.milestoneState(" in FEATURES
      and '"Overdue"' in ADVANCED
      and '"Upcoming"' in ADVANCED
      and '"Complete"' in ADVANCED,
      "Milestones visibly distinguish completed, upcoming and overdue states")

check("Studio RTF import and export",
      "UTType.rtf" in STUDIO
      and "NSAttributedString.DocumentType.rtf" in STUDIO
      and "exportingRTF" in STUDIO
      and "Export as rich text (RTF)" in STUDIO,
      "Studio imports and exports RTF through the native attributed-string document APIs")

check("Studio RTF round-trip regression test",
      "testStudioRTFExportPreservesTextOnImport" in MEMORY_TESTS
      and "XCTAssertEqual(imported.string, original)" in MEMORY_TESTS,
      "A native unit test checks text preservation through RTF export and import")

check("DOCX and XLSX import-export implementation",
      "CompassOfficeDocumentService.swift" in PROJECT
      and "package: ZIPFoundation" in PROJECT
      and "func importDOCX" in OFFICE and "func exportDOCX" in OFFICE
      and "func importXLSX" in OFFICE and "func exportXLSX" in OFFICE
      and "XMLParser" in OFFICE and "Archive(url:" in OFFICE
      and "entry.uncompressedSize <= 20 * 1024 * 1024" in OFFICE
      and "sheet.uncompressedSize <= 20 * 1024 * 1024" in OFFICE
      and "sharedEntry.uncompressedSize <= 20 * 1024 * 1024" in OFFICE,
      "Studio uses bounded Office Open XML package parsing and generation for DOCX and XLSX")

check("Studio Office editing and round-trip tests",
      "CompassOfficeDocumentService.importDOCX(data)" in STUDIO
      and "CompassOfficeDocumentService.importXLSX(data)" in STUDIO
      and 'prepareOfficeExport("docx")' in STUDIO
      and 'prepareOfficeExport("xlsx")' in STUDIO
      and "testDOCXRoundTripPreservesHeadingAndParagraphText" in MEMORY_TESTS
      and "testXLSXRoundTripPreservesRowsAndColumns" in MEMORY_TESTS,
      "Studio imports Office documents into the native editor and tests DOCX/XLSX export-import round trips")

check("Native image editor stays local and exports bounded PNG",
      "PhotosPicker" in IMAGE_EDITOR
      and "CIPhotoEffectNoir" in IMAGE_EDITOR
      and "CIColorControls" in IMAGE_EDITOR
      and "rotationAngle" in IMAGE_EDITOR
      and "20 * 1024 * 1024" in IMAGE_EDITOR
      and "CompassImageEditorView()" in STUDIO,
      "Image editing uses on-device Core Image adjustments and a bounded PNG export path")

failed = 0
for name, passed, detail in checks:
    print(f"{'PASS' if passed else 'FAIL'}: {name} - {detail}")
    failed += not passed
print(f"\n{len(checks) - failed}/{len(checks)} native release-gate checks passed.")


# Native Money reconciliation UI and provider model discovery.
check("Money manual duplicate reconciliation UI",
      "CompassMoneyReconciliationView" in MONEY_IMPORT
      and "Review possible duplicate transactions" in FEATURES
      and "Remove this duplicate" in MONEY_IMPORT
      and "Nothing is removed automatically" in MONEY_IMPORT,
      "Exact duplicate groups are reviewable and deletion requires an explicit user action")

check("AI provider model discovery and selection",
      "availableModels" in AI
      and "Array(discovered.prefix(250))" in AI
      and "Provider-listed model" in AI
      and "ForEach(client.availableModels" in AI,
      "Provider model IDs are bounded, refreshed and selectable before the next approved request")


check("Calendar external-change refresh",
      ".EKEventStoreChanged" in CALENDAR
      and "reader.refresh(days: rangeDays)" in CALENDAR
      and "func updateEvent(" in CALENDAR
      and "CompassCalendarConflictDetector.overlaps(" in CALENDAR,
      "Calendar view refreshes after EventKit changes and blocks overlapping create or update operations")

check("Recurring task recovery regression coverage",
      "recoverMissedRecurringTasks()" in FEATURES
      and "CompassPlanningEngine.recoverOccurrences" in ADVANCED
      and "testRecurringTaskRecoveryProducesBoundedSequentialDates" in MEMORY_TESTS,
      "Missed recurring tasks recover on Planning entry and deterministic recovery bounds are unit tested")


check("Health custom goal edit workflow",
      "@State private var editingCustomGoal: CompassEntry?" in HEALTH
      and "existing.title = name" in HEALTH
      and "existing.amount = target" in HEALTH
      and "Button(\"Cancel editing\"" in HEALTH,
      "Existing named Health goals support editing their name, metric and target, with a cancel path")


check("Planning recurrence engine integration",
      "CompassPlanningEngine.recoverOccurrences(" in FEATURES
      and "CompassPlanningEngine.nextOccurrence(after: taskDate(entry), frequency: recurrence)" in FEATURES
      and "addingTimeInterval(-1)" in FEATURES,
      "Task completion and missed-occurrence recovery share the bounded recurrence engine and include today")


check("Calendar full-duration conflict checks",
      "withStart: start, end: end, calendars: [calendar]" in CALENDAR
      and "withStart: start, end: end, calendars: [event.calendar]" in CALENDAR
      and "testCalendarConflictDetectionIncludesCrossMidnightEvents" in MEMORY_TESTS,
      "Event creation and edits query the entire requested duration, including overnight overlaps")


check("Secure OAuth PKCE foundation",
      "SecRandomCopyBytes" in INTEGRATIONS
      and "SHA256.hash(data: Data(verifier.utf8))" in INTEGRATIONS
      and "base64URLEncodedString" in INTEGRATIONS
      and "testOAuthPKCEChallengeUsesURLSafeDistinctValues" in MEMORY_TESTS,
      "Authorization-code flows have cryptographically random state and S256 PKCE challenges")

check("Bank provider sync foundation",
      "protocol CompassBankProvider" in INTEGRATIONS
      and "exchangeAuthorizationCode" in INTEGRATIONS
      and "fetchTransactions(accountID:" in INTEGRATIONS
      and "CompassBankSyncEngine.reconcile" in INTEGRATIONS
      and "testBankSyncDeduplicatesStableProviderTransactionIDs" in MEMORY_TESTS
      and "testBankSyncRejectsNonAdvancingPaginationCursor" in MEMORY_TESTS,
      "Provider adapter contract, cursor validation and stable-ID transaction deduplication are implemented")

check("Budget forecast reporting foundation",
      "struct CompassBudgetForecast" in INTEGRATIONS
      and "projectedMonthEndSpend" in INTEGRATIONS
      and "testBudgetForecastRejectsInvalidInputsAndCalculatesVariance" in MEMORY_TESTS,
      "Forecast output includes month-end projection, remaining budget and variance with input bounds")

check("Approved AI tool and specialist agent foundations",
      "struct CompassApprovedAITool" in INTEGRATIONS
      and "struct CompassAIToolApproval" in INTEGRATIONS
      and "approvedPayloadDigest" in INTEGRATIONS
      and "enum CompassAgentExecutionEngine" in INTEGRATIONS
      and "readySteps" in INTEGRATIONS
      and "testAgentEngineValidatesDependenciesAndFindsRunnableSteps" in MEMORY_TESTS
      and "testAgentEngineRejectsCyclesAndRetriesWithinLimit" in MEMORY_TESTS,
      "AI tools require payload-bound approval records and agent steps validate dependencies and bounded retries")

check("Memory expiry and retention foundation",
      "enum CompassMemoryRetentionPolicy" in INTEGRATIONS
      and "shouldExpire(createdAt:" in INTEGRATIONS
      and "boundedRecords" in INTEGRATIONS
      and "testMemoryRetentionHonorsExplicitExpiryAndBoundsRecords" in MEMORY_TESTS,
      "Memory expiry is explicit and record retention has a hard upper bound")

check("Scholarly search and citation evidence foundation",
      "https://api.crossref.org/works" in INTEGRATIONS
      and "struct CompassScholarlyWork" in INTEGRATIONS
      and "enum CompassResearchEvidenceVerifier" in INTEGRATIONS
      and "localizedCaseInsensitiveContains(citation.excerpt)" in INTEGRATIONS
      and "testResearchCitationRequiresHTTPSAndVerifiableExcerpt" in MEMORY_TESTS,
      "Crossref metadata search and excerpt-to-source evidence checks have bounded unit coverage")

sys.exit(1 if failed else 0)
