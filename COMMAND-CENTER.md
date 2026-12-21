# Compass 2.2 local command center

This release upgrades the visual shell across the existing life systems without changing the encrypted storage schema, the backend token or provider configuration, or the trusted-device feature. No external fonts, images, scripts or paid services are introduced.

- Home presents recorded daily spending, tasks, wellness log totals, schedule, agent reports, quick logging and shortcuts.
- Main navigation makes Agents a primary destination; desktop widths have a sidebar with additional frequently used screens.
- Searchable tools are grouped by purpose, while all existing routes, direct connections and log modules remain available.
- Chat keeps the same text composer, voice controls, approved-action system and offline command parser, with local starter commands.
- Agent missions include three editable, local-only templates for morning briefing, weekly review and project planning. Creating a template saves a validated mission; the user explicitly chooses a manual or open-app schedule. Saved and failed missions retain their existing controls and results.
- The service worker caches the new CSS and JavaScript for offline access. GitHub Pages stages the new assets and exercises responsive viewport checks and a local template mission in the Chromium smoke test.

## Remaining work

The optional 2.1 private backend remains compatible. Cloud workers, continuous background execution, connected accounts and external AI depend on an authorized running backend; this UI release does not provision one or change paid-service flags. Native iPhone companion installation still needs signing and device testing. The free local version continues to work while open, without a model subscription. Visual improvement is subjective, not a measured multiplier.
