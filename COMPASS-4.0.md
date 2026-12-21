# Compass 4.0 — phases 11–20

The browser application remains free-first, local and encrypted. No paid provider or hosting service was activated. This release extends Compass 3.0 and keeps its existing capabilities. Local decision support is deterministic, not a trained language model.

| Phase | Shipped implementation | Boundaries |
|---|---|---|
| 11. Independent reasoning | Private task scoring by actual due dates, explicit priorities, estimated effort and linked unfinished goals. Local briefing and recall commands. | Not a replacement for a general-purpose large language model; optional existing Ollama/Groq/free-provider connections require setup. |
| 12. Adaptive memory | Editable encrypted preferences/lessons, local indexed recall over real notes, corrections, explicit forget. | No hidden capture, model training or semantic embeddings; matching is lexical. |
| 13. Autonomous tasks | Consent-gated daily/weekly local task rules, deduplication, pausing, bounded receipts and no missed-day floods. Existing coordinated missions remain available. | Runs only open, visible and unlocked. No auto-payments, messages, external actions, or silently changed calendar. |
| 14. Internet intelligence | Review saved public lookups of identical topics, compare new/absent URLs and changed metadata; optional server records deltas against last successful result. | Internet and active configured backend required where applicable. No claims of comprehensive real-time search, authenticity or verified truth. |
| 15. Voice and personality | Relative speed and explicit device-only English synthesis setting, tracked speech test, existing conversation console and tone. | Browser synthesis localService flag is relied on; speech recognition may be remote; foreground only, no always-on wake or new neural model. |
| 16. Life optimization | Conflict-aware focus planning around recorded appointments, user-set task estimates, ranked priorities, calendar preview and explicit approval, stale-plan rejection. | Calendar blocks are suggestions and stay local; no silent remote sync. No automatic health prescriptions or inferred psychological profiles. |
| 17. Finance intelligence | User-entered cash scenario through a date, cents arithmetic, unpaid recorded liabilities, expected income, additional spending and reserve. | Model depends on manually verified inputs. Not a live balance, investment advice or a guaranteed forecast. Existing banking adapter is optional. |
| 18. iPhone integration | Native authenticated companion links to new intelligence workspace via protected web deep link, retains widgets, Siri and manual HealthKit export. | Native code requires build, signing and physical-device testing; no CarPlay, background voice, or new HealthKit continuous sync. |
| 19. Security and recovery | AES-GCM readback of saved vault and checkpoint using unlocked key, validation, optional once-daily foreground verification, encrypted backup export and separate manual recovery. | Not independent security certification. No autonomous destructive restore, no new off-device backup or bypass of passphrase protection. |
| 20. Reliability and performance | Complete versioned offline shell installed before activation, reload prompt, bounded measured synchronous render p95, existing server metrics, regression tests. | No measured paint or network latency improvement claims. Always-on server operations still require an active host. |

## How to use
Open Compass Studio > Intelligence. Try "brief me", "recall about [topic]", or "open autopilot". Use Today to set task priority, duration and goal, then generate and review a focus plan before adding calendar events. Save only explicit memory and lessons. Approve recurrence rules in Autopilot. Use Research to compare two successful lookups; System verifies your stored encrypted vault without uploading data.

## Verification
Run `node tests/browser-check.mjs` and the backend test suite. The Pages workflow additionally tests the actual Chromium interface, approved calendar creation, local automation, authenticated readback and offline persistence. Native simulator builds are separate from signed physical-device verification.
