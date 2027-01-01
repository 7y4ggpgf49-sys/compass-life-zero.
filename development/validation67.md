# Compass 1.6 • Build 67 engineering record

**Release withheld.** This is a development checkpoint on compass-1-6-native. The preceding tested native snapshot is c5495a7 (Build 66). The guided session work starts in 4866861 and continues in 9d21ad6. No personal device data was used or changed.

## Implementation and evidence

| Workflow | What changed | Boundary |
|---|---|---|
| Continue | VerificationHost reserves space for a compact expandable island. The new primary screen starts or resumes one session. Technical verification, exports, connections and crash tools remain available. | Fullscreen sessions own their navigation stack. Coverage across all modal hosts, VoiceOver and keyboards needs testing. |
| Session queue | GuideSession uses the existing encrypted verification ledger. It supports 13 scopes, setup state, service dependencies, reusable evidence, draft priority, previous, skip, retry, pause, comment and build migration. | The queue ranks work using deterministic estimates. It lacks automatic goal-based ranking, cumulative budgets, universal gating of dependent steps and every pending operation. |
| Navigation | Direct paths include Life Setup questions, account details, crew profiles, diagnostic screens, workspace routes and a 48-case native destination switch covering a mix of workspaces and nested screens. Tagged inputs can scroll and outline via WorkspaceJourney. | A switch case is not proof the owner resolves. Workspace-owned inputs, conditional forms, tabs, menus, modal stacks and dynamic labels need additional mappings and interaction tests. |
| Life Setup | The same session loads earlier answers. Confirmed, estimated, declined, inapplicable, skipped and stale values retain distinct treatment. Additional topics cover debt, savings, education, commitments, business, career and priorities. Confirmed fresh goals feed form suggestions. | No automatic financial writes. The session does not infer missing fields from all receipts, documents, service history or screenshots. Cross-store undo is incomplete. |
| Friday | Existing voice and text routing recognizes specific setup, interview, review, repair, service, automatic, resume, skip, previous and retry requests. The guide reuses the active Friday and speech service. | Commands start or steer sessions. They do not independently repair every service. Arbitrary paraphrases, gesture pointing and approval handling in all modal states remain open. |
| Evidence | A page open does not produce a pass. Outcomes are explicit or from existing diagnostics. Reports distinguish device and simulator user observations, record reopen counts and deferral, and exclude user comments. | Reopening is not repair. An observed pass is user attestation. No hardware pass is claimed. |
| Scenarios | From Life Pulse with financial review enabled or Cash outlook, model a job, class or move against three prior calendar months with recurring bills, spending cuts, after-tax income deltas, cost changes, upfront costs and extra time. | Dollar estimates depend on input completeness. No automatic transfers, new missions, provider requests or external commitments. Long-range branching, calibration and outcome tracking remain open. |

## Reproducible checks

- The Swift checks in ios-rebuild/Tests/alerts.sh, build11.sh and build12.sh passed on Linux. See portable67.txt. Apple-only suites have separate evidence. Standalone LifeInterview, AccessProbe and StudioLayout passed. Source parsing is not Apple type checking.
- Five inventory tests and five tracker tests passed. 6,770 indexed native source sites plus supplemental requirements yielded 7,208 unique checks with resolved dependencies, including 66 Life Setup fields, 22 adapter definitions and 30 agent roles. These are registrations only.
- Three isolated ledger round trips with 21,624 recorded results passed. The test checked privacy canaries, duplicate imports and upgrade invalidation. 2,048 Unicode turns and 1,000 synthetic two-stage mission histories passed portable recovery checks.
- GitHub regression run 52879207809 for 9d21ad6 passed 89 backend cases, 8 device-script cases, 47 simulated browser checks, 157 encrypted command-path checks, container build and dependency checks. Device scripts do not operate an iPhone. The commands job in 52879208023 passed.

## Open acceptance and dependencies

master.json lists the existing 93 unfinished phases and 330 open requirement groups, 30 agent profiles, connection prerequisites and 46 supplemental scope entries. Extensions are normalized summaries. The reference to 41 decisions did not include a separate numbered list. Full source equivalence and every 22-layer acceptance gate have yet to be verified.

Remaining coding includes universal target registration, permission-aware source retrieval and autofill, per-operation verification, diagnostic recovery, full agent duties and independent remote execution, knowledge provenance, longitudinal forecasting and opportunity evaluation, adaptive workspace generation, advanced visual and performance work. No claim is made for live authentication, paid provider use or completed acquisition of character assets.

Required external evidence includes the matching personal signing identity, an iPhone with existing data and an isolated test installation, compatible provisioned Watch and HealthKit capabilities, test calendar and reminders access, microphone and notification grants, configured private server and authorized external provider accounts. Never submit secrets in reports. Personal packaging excludes the Watch companion and plug-ins. Use the provisioned target for those tests. Keep the prior installation and a verified encrypted backup before any upgrade.

## Physical validation sequence

1. Back up with the existing installation and confirm recovery on an isolated copy. Update with matching identifiers. Compare saved answers, test history, Friday transcript, pending missions, permissions and record counts.
2. Open Continue, run safe diagnostics, interrupt and resume. Test cancellation, thermal protection and access denial. Verify a failed check remains unresolved after navigation and skip.
3. In a disposable interview exercise conditional debt and business questions, change the savings subject, undo, decline, pause during a draft, terminate and reopen. Compare exact active ID, revision, text and applicability.
4. Select custom tagged fields and service checks. Confirm focus, contrast and scroll using keyboard, Dynamic Type, VoiceOver and Reduce Motion. Navigate back without losing a working draft. Confirm unsupported targets stay unverified.
5. Compare notification scheduling with actual sound, tap destination and Watch delivery. Verify account expiry, offline recovery, denied access and no repeated external write. Use sandbox accounts and no payments or messages.
6. Compare projections with a known disposable ledger. Verify costs, missing periods and no real record mutation. Review agent rejection, emergency stop and interrupted workflows.
7. Export failure-only TXT, PDF and JSON. Inspect for confidential content and verify IDs and test methods. Run 30-second, 2-, 5-, 15- and 30-minute sessions, measure actual frame and input latency, thermal state, energy and memory. Build 66 simulator stalls remain unresolved until measured and repaired.

## Full-catalog guide matrix

Run `bash development/guide-matrix.sh` from the root. The optimized Swift test compared repeated orderings in all 13 scopes, every declared workspace including the two provisioned-only routes, the 30 default role IDs, precedence of service entries over their probes, custom filtering and cross-build resume without recording a pass. It used a fresh catalog without real user records. The blank ledger had 418 guided entries and 7,208 total registered items. That difference is deliberate. Only six local groups are automatic checks. The matrix cannot verify SwiftUI interactions. See matrix67.txt.
