# Compass 2.1: agent platform

## Free-first mode

The Pages app has a specialist team, multi-step missions, daily proactive priority reviews, and reviewable follow-up tasks. Mission steps and audit entries save in the existing encrypted device vault. No paid provider is required for local missions. Select Agents > Missions to create a mission, and Run / resume to execute it. A failed step retains previously completed reports. Automatic local missions only execute when the web app is open, visible and unlocked.

## Optional private backend

The existing owner-token-protected backend has persistent public jobs, retry leases, cancellation, bounded provider quotas, and generic optional push notifications. No additional account or hosting purchase is required to use the local web app. A private server must be deployed, reachable over HTTPS and running to execute jobs when the app is closed. Sleeping hosts do not execute in real time. Repeat intervals on the server are fixed 24-hour / 7-day intervals, not local daylight-saving-aware schedules.

Update the existing backend to this release. Keep the private encrypted state volume, existing owner key, allowed origin, and HTTPS configuration. Never put tokens or secrets in GitHub Pages or a public repository. Start with:
 
- ENABLE_AGENT_JOBS=true
- ENABLE_PUBLIC_RESEARCH=true

Public search jobs use the existing public knowledge search without paid search fallback. Cloud workers display server status, schedules, results, source URLs, retries, cancellation and removal. Schedule with explicit confirmation. Optionally configure the existing web push feature and subscribe a device first.

For the optional restricted public browser reader, install Chromium on the private server or build the Docker image with `--build-arg INSTALL_AGENT_BROWSER=true`. Set ENABLE_AGENT_BROWSER=true and AGENT_CHROMIUM_PATH=/usr/bin/chromium. The host must support Chromium's sandbox. Do not disable the sandbox to work around a hosting error. This feature fetches bounded public HTML from exactly Wikipedia, MDN and Python documentation, with no redirects; renders offline (JavaScript and subresources disabled), and returns text and provenance. It is not a general-purpose remote desktop, authenticated browser or form submission tool. Browser integration depends on deployment configuration and must be tested on the host.

The optional public reasoning step uses an existing Ollama or Groq configuration, with no automatic paid-provider fallback. Configure the provider's own no-charge limits before use. Third-party free limits can change. Gmail and Google Calendar steps are read-only and use existing user-authorized adapters. Only explicitly approved public topics go to the public reasoning worker. Reports from private workers are never attached to its request. No agent sends email, purchases items or performs irreversible external actions on its own.

## Phone/voice

Existing voice recognition and interruption support is retained. Try "Open missions", "Run mission Morning review", "Stop current mission", "Show agent status" or "Open agent review." The browser needs microphone permission; background and lock-screen speech availability vary by OS. The iOS companion source includes Face ID-protected links and a local generic agent review notification. The source requires Xcode signing and installation to run on an iPhone; the web app is independently available. Native review notifications do not execute server jobs.

## Security and reliability

Local agent permissions and external per-run approvals are separate. The backend rejects invalid inputs and unapproved schedules; server jobs can be cancelled separately. The encrypted state retains a bounded audit and completed reports. The no-password trusted-device preference is unchanged. As before, anyone with access to a trusted browser profile may open that vault; use a device lock and keep the recovery passphrase. Independent security review is still needed before storing sensitive real records. The tests cover local encrypted mission progression, failure and retry, privacy boundaries, scheduler leases, input validation, and mocked restricted browser behavior. GitHub Actions additionally builds the website, runs browser checks, builds the backend image, and attempts an unsigned iOS simulator build.
